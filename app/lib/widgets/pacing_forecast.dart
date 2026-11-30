import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../services/live_pacing_coach.dart';
import '../services/tracking_policies.dart';

Future<void> showPacingForecast(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.readColors.surface,
      builder: (_) => const _PacingForecast(),
    );

class _PacingForecast extends StatefulWidget {
  const _PacingForecast();

  @override
  State<_PacingForecast> createState() => _PacingForecastState();
}

class _PacingForecastState extends State<_PacingForecast> {
  static const _fullMarathon = 42.195;
  static const _distances = <(String, double)>[
    ('全马', _fullMarathon),
    ('半马', 21.0975),
    ('30 km', 30),
    ('10 km', 10),
    ('5 km', 5),
  ];

  final _pace = TextEditingController(text: '7:06');
  double _distance = _fullMarathon;

  @override
  void dispose() {
    _pace.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parsed = parsePaceInput(_pace.text.trim());
    final pace = parsed != null && PrefsPaceGuard.valid(parsed) ? parsed : null;
    final finish = pace == null
        ? '—'
        : LivePacingCoach.formatClock((_distance * pace).round());

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '配速预测完赛表'.tr,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭'.tr,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text('按固定平均配速估算，不会修改跑步目标。'.tr),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('forecast-pace-input'),
                controller: _pace,
                keyboardType: TextInputType.datetime,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: '平均配速'.tr,
                  suffixText: '/km',
                  helperText: '例如 7:06（每公里 7 分 06 秒）'.tr,
                  errorText: pace == null ? '请输入 1:30–30:00 的配速'.tr : null,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final (label, km) in _distances)
                    ChoiceChip(
                      key: ValueKey('forecast-distance-$km'),
                      label: Text(label.tr),
                      selected: _distance == km,
                      onSelected: (_) => setState(() => _distance = km),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              _ForecastRow(
                label: '${'预计完赛'.tr} · ${_kmLabel(_distance)} km',
                time: finish,
                isFinish: true,
              ),
              const Divider(height: 16),
              for (final km in [5, 10, 20, 30])
                if (km < _distance)
                  _ForecastRow(
                    key: ValueKey('forecast-checkpoint-$km'),
                    label: '$km km',
                    time: pace == null
                        ? '—'
                        : LivePacingCoach.formatClock((km * pace).round()),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  static String _kmLabel(double km) =>
      km.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
}

class _ForecastRow extends StatelessWidget {
  const _ForecastRow({
    super.key,
    required this.label,
    required this.time,
    this.isFinish = false,
  });

  final String label;
  final String time;
  final bool isFinish;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: isFinish ? theme.textTheme.titleMedium : null,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            time,
            key: isFinish ? const ValueKey('forecast-finish-time') : null,
            style: isFinish
                ? theme.textTheme.titleLarge
                : theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
