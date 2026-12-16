import logging
import smtplib
from email.message import EmailMessage

from ..config import get_settings

logger = logging.getLogger("sentiment.email")


def send_email(to: str, subject: str, body: str) -> None:
    s = get_settings()
    if not s.smtp_host:
        # Développement : le code apparaît dans la console du serveur.
        logger.warning("[E-MAIL SIMULÉ] à=%s | %s | %s", to, subject, body)
        return
    msg = EmailMessage()
    msg["From"], msg["To"], msg["Subject"] = s.smtp_from, to, subject
    msg.set_content(body)
    try:
        with smtplib.SMTP(s.smtp_host, s.smtp_port, timeout=10) as smtp:
            smtp.starttls()
            if s.smtp_user:
                smtp.login(s.smtp_user, s.smtp_password or "")
            smtp.send_message(msg)
    except Exception:
        logger.exception("Échec d'envoi d'e-mail")
