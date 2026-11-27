import 'package:flutter/material.dart';

import '../core/training_plan_style.dart';

class TrainingPlanNavBar extends StatelessWidget {
  const TrainingPlanNavBar({
    super.key,
    required this.index,
    required this.onSelected,
  });

  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final style = TrainingPlanAppearance.of(context);
    final ink = TrainingPlanInk.of(context);
    final rhythm = style == TrainingPlanStyle.rhythm;
    final readout = style == TrainingPlanStyle.readout;
    final labels = switch (style) {
      TrainingPlanStyle.readout => const ['今日训练', '全部安排', '周计划'],
      TrainingPlanStyle.rhythm => const ['每日', '全部', '每周'],
      TrainingPlanStyle.journal => const ['今日', '全部', '周计划'],
    };
    const keys = [
      'training-open-today',
      'training-open-all',
      'training-open-week',
    ];
    const descriptions = ['今日训练', '全部安排', '周计划'];
    final icons = [
      readout ? Icons.monitor_heart_outlined : Icons.today_outlined,
      Icons.format_list_bulleted,
      Icons.bar_chart_rounded,
    ];
    return Material(
      color: readout ? ink.canvas : ink.paper,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: style == TrainingPlanStyle.journal ? ink.ink : ink.line,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: index == i,
                        button: true,
                        label: descriptions[i],
                        child: Tooltip(
                          message: descriptions[i],
                          excludeFromSemantics: true,
                          child: InkWell(
                            key: ValueKey(keys[i]),
                            onTap: () => onSelected(i),
                            child: ExcludeSemantics(
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 54,
                                ),
                                margin: EdgeInsets.symmetric(
                                  horizontal: rhythm ? 8 : 3,
                                  vertical: rhythm ? 5 : 0,
                                ),
                                decoration: BoxDecoration(
                                  color: rhythm && index == i
                                      ? ink.accent.withAlpha(24)
                                      : null,
                                  borderRadius: rhythm
                                      ? BorderRadius.circular(12)
                                      : null,
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (!rhythm && i == index)
                                      Positioned(
                                        top: 0,
                                        child: Container(
                                          width: readout ? 60 : 24,
                                          height: 3,
                                          color: ink.accent,
                                        ),
                                      ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                        vertical: 5,
                                      ),
                                      child: Flex(
                                        direction: rhythm
                                            ? Axis.vertical
                                            : Axis.horizontal,
                                        mainAxisSize: MainAxisSize.min,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          if (style !=
                                              TrainingPlanStyle.journal) ...[
                                            Icon(
                                              icons[i],
                                              size: rhythm ? 17 : 14,
                                              color: i == index
                                                  ? ink.accent
                                                  : ink.muted,
                                            ),
                                            SizedBox(
                                              width: readout ? 5 : 0,
                                              height: rhythm ? 1 : 0,
                                            ),
                                          ],
                                          Flexible(
                                            flex: readout ? 1 : 0,
                                            child: Text(
                                              labels[i],
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize:
                                                    style ==
                                                        TrainingPlanStyle
                                                            .journal
                                                    ? 14
                                                    : 12,
                                                fontWeight: i == index
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: i == index
                                                    ? ink.accent
                                                    : ink.ink,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
