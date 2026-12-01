import 'package:flutter/material.dart';

import '../core/i18n.dart';

import '../services/body_weight_service.dart';

/// A fresh, unchecked choice per request. Caller discloses the named provider
/// and all other data in the same dialog; declining weight never blocks AI.
class WeightAiConsent extends StatelessWidget {
  const WeightAiConsent({
    super.key,
    required this.summary,
    required this.selected,
    required this.onChanged,
    this.unavailable = false,
  });
  final BodyWeightSummary? summary;
  final bool unavailable;
  String _disclosure(BodyWeightSummary data) {
    if (!LocaleController.instance.isEnglish) return data.disclosure;
    final snapshot = data.toJson();
    final before = snapshot['previous7DaysCount'];
    final recent = snapshot['latest7DaysCount'];
    String mean(String key) => (snapshot[key] as num).toStringAsFixed(2);
    final trend = data.trendUsable
        ? 'Previous and latest 7-day means: ${mean('previous7DaysMeanKg')} kg '
              '($before measurements) and ${mean('latest7DaysMeanKg')} kg '
              '($recent measurements). Change: ${data.changeInWeeklyMeanKg!.toStringAsFixed(2)} kg. '
              'This provides training context and does not measure fitness.'
        : 'Not enough measurements for a trend: $before in the previous 7 days '
              'and $recent in the latest 7 days. Each period needs at least three measured days. '
              'No load adjustment will be based on this.';
    return '${data.records.first.date} to ${data.records.last.date}, '
        '${data.records.length} measurements. First and latest: '
        '${data.records.first.kg.toStringAsFixed(1)} → ${data.records.last.kg.toStringAsFixed(1)} kg. '
        'This sends the first and latest dates and weights, weight difference, number of measurements, '
        'summary date, days since the latest measurement, both 7-day counts and means, '
        'the change in means, and whether a trend is usable. Individual daily entries are excluded.\n$trend';
  }

  final bool selected;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => summary == null
      ? Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            unavailable
                ? '体重记录暂时无法读取，本次不发送体重，仍可继续生成。'.tr
                : '不发送体重：最近 28 天没有测量记录。'.tr,
          ),
        )
      : CheckboxListTile(
          key: const Key('weight-ai-consent'),
          contentPadding: EdgeInsets.zero,
          value: selected,
          onChanged: (value) => onChanged(value ?? false),
          title: Text('本次同意向上述服务发送体重摘要（可选）'.tr),
          subtitle: Text(
            '{0}\n属于个人健康相关信息；不用于减重建议或单凭体重加量。不勾选仍可生成计划。'.trArgs([
              _disclosure(summary!),
            ]),
          ),
        );
}
