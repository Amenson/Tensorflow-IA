import math
import threading
import time
from collections import defaultdict, deque

from fastapi import HTTPException, Request

_PRUNE_EVERY = 1000  # nombre d'appels entre deux nettoyages des clés expirées


class RateLimiter:
    """Fenêtre glissante en mémoire (suffisant pour un processus unique ; Redis sinon)."""

    def __init__(self, max_calls: int, window_seconds: int):
        self.max_calls = max_calls
        self.window = window_seconds
        self._calls: dict[str, deque] = defaultdict(deque)
        self._lock = threading.Lock()
        self._seen = 0

    def check(self, key: str) -> None:
        now = time.monotonic()
        with self._lock:
            self._seen += 1
            if self._seen % _PRUNE_EVERY == 0:
                self._prune(now)
            q = self._calls[key]
            while q and now - q[0] > self.window:
                q.popleft()
            if len(q) >= self.max_calls:
                retry_after = max(1, math.ceil(self.window - (now - q[0])))
                raise HTTPException(
                    status_code=429,
                    detail="Trop de requêtes. Veuillez patienter quelques instants.",
                    headers={"Retry-After": str(retry_after)},
                )
            q.append(now)

    def _prune(self, now: float) -> None:
        """Vide les clés dont la fenêtre est entièrement expirée (mémoire bornée)."""
        for key in [k for k, q in self._calls.items() if not q or now - q[-1] > self.window]:
            del self._calls[key]

    def reset(self) -> None:
        with self._lock:
            self._calls.clear()


def client_ip(request: Request) -> str:
    # Derrière un proxy de confiance, configurez uvicorn --proxy-headers.
    return request.client.host if request.client else "inconnu"
