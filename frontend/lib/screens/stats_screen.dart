import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../state/auth_state.dart';
import '../widgets/common.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  late final ShellController _shell;
  String _period = '7d';
  Stats? _stats;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _shell = context.read<ShellController>();
    _shell.addListener(_onTab);
  }

  @override
  void dispose() {
    _shell.removeListener(_onTab);
    super.dispose();
  }

  void _onTab() {
    if (_shell.index == 2 && context.read<AuthState>().isAuthenticated) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await context.read<AuthState>().api.statistics(_period);
      if (mounted) setState(() => _stats = s);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!context.watch<AuthState>().isAuthenticated) return const LoginPrompt(what: 'à vos statistiques');
    final s = _stats;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
        const PageTitle('Statistiques'),
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: AppColors.track, borderRadius: BorderRadius.circular(16)),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(side: BorderSide.none, minimumSize: const Size.fromHeight(44)),
            segments: const [
              ButtonSegment(value: '7d', label: Text('7 jours')),
              ButtonSegment(value: '30d', label: Text('30 jours')),
              ButtonSegment(value: 'all', label: Text('Tout')),
            ],
            selected: {_period},
            onSelectionChanged: (v) {
              setState(() => _period = v.first);
              _load();
            },
          ),
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[Banner2(_error!), const SizedBox(height: 12)],
        if (_loading && s == null)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
        else if (s == null)
          const EmptyState(icon: Icons.bar_chart, title: 'Aucune donnée', subtitle: 'Tirez pour actualiser.')
        else if (s.total == 0)
          const EmptyState(icon: Icons.bar_chart, title: 'Aucune analyse sur cette période', subtitle: "Enregistrez des analyses pour voir vos statistiques."),
        if (s != null && s.total > 0) ...[
          AppCard(
            child: Row(children: [
              SizedBox(width: 130, height: 130, child: CustomPaint(painter: _DonutPainter(s), child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${s.total}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                Text(s.total > 1 ? 'analyses' : 'analyse', style: const TextStyle(color: AppColors.muted)),
              ])))),
              const SizedBox(width: 20),
              Expanded(
                child: Column(children: [
                  for (final st in SentimentStyle.all)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(children: [
                        Container(width: 14, height: 14, decoration: BoxDecoration(color: st.color, shape: BoxShape.circle)),
                        const SizedBox(width: 10),
                        Text(st.label, style: const TextStyle(fontSize: 17)),
                        const Spacer(),
                        Text('${s.percentages.of(st.key).round()} %', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          AppCard(child: _ActivityChart(daily: s.daily)),
        ],
      ]),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.s);
  final Stats s;
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.17;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final total = s.total.toDouble();
    var start = -math.pi / 2;
    for (final st in SentimentStyle.all) {
      final value = s.counts.of(st.key);
      if (value <= 0) continue;
      final sweep = value / total * math.pi * 2;
      canvas.drawArc(rect, start, sweep, false, Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = st.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.s != s;
}

class _ActivityChart extends StatelessWidget {
  const _ActivityChart({required this.daily});
  final List<MapEntry<DateTime, int>> daily;
  @override
  Widget build(BuildContext context) {
    final maxCount = daily.map((e) => e.value).fold<int>(1, math.max);
    final peak = daily.map((e) => e.value).fold<int>(0, math.max);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Row(children: [
        Text('Activité', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Spacer(),
        Text('7 derniers jours', style: TextStyle(color: AppColors.muted)),
      ]),
      const SizedBox(height: 16),
      SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final e in daily)
            Expanded(
              child: Semantics(
                label: '${DateFormat('EEEE', 'fr_FR').format(e.key)} : ${e.value} analyses',
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (e.value > 0) Text('${e.value}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    height: 6 + 100 * (e.value / maxCount),
                    decoration: BoxDecoration(
                      color: (e.value == peak && peak > 0) ? AppColors.blue : const Color(0xFFC9D3F5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(DateFormat('E', 'fr_FR').format(e.key).substring(0, 1).toUpperCase(),
                      style: const TextStyle(color: AppColors.muted, fontSize: 16)),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }
}
