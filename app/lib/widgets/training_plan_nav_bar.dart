import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/i18n.dart';
import 'app_nav_bar.dart';

/// 训练计划页的三段导航：今日、全部、周计划。外观与底部主导航同一套语言，
/// 标签由主题给出（起跑读数说「今日训练 / 全部安排 / 周计划」，
/// 周节奏说「每日 / 全部 / 每周」，其余说「今日 / 全部 / 周计划」）。
class TrainingPlanNavBar extends StatelessWidget {
  const TrainingPlanNavBar({
    super.key,
    required this.index,
    required this.onSelected,
  });

  final int index;
  final ValueChanged<int> onSelected;

  static const keys = [
    'training-open-today',
    'training-open-all',
    'training-open-week',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final icons = [
      c.trainingLayout == TrainingLayout.readout
          ? Icons.monitor_heart_outlined
          : Icons.today_outlined,
      Icons.format_list_bulleted,
      Icons.bar_chart_rounded,
    ];
    final labels = c.trainingNavLabels;
    return AppNavBar(
      index: index,
      onSelected: onSelected,
      items: [
        for (var i = 0; i < 3; i++)
          NavItem(
            icon: icons[i],
            activeIcon: icons[i],
            label: labels[i].tr,
            semanticLabel: const ['今日训练', '全部安排', '周计划'][i].tr,
            widgetKey: ValueKey(keys[i]),
          ),
      ],
    );
  }
}
