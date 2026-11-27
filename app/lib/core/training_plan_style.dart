import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum TrainingPlanStyle {
  readout('起跑读数', Icons.speed_outlined),
  rhythm('周节奏', Icons.bar_chart_rounded),
  journal('训练手账', Icons.menu_book_outlined);

  const TrainingPlanStyle(this.label, this.icon);
  final String label;
  final IconData icon;

  static const _preference = 'training_plan_appearance';

  static Future<TrainingPlanStyle> load() async {
    final value = (await SharedPreferences.getInstance()).get(_preference);
    return values.where((style) => style.name == value).firstOrNull ?? rhythm;
  }

  Future<bool> save() async =>
      (await SharedPreferences.getInstance()).setString(_preference, name);
}

class TrainingPlanAppearance extends InheritedWidget {
  const TrainingPlanAppearance({
    super.key,
    required this.style,
    required super.child,
  });

  final TrainingPlanStyle style;

  static TrainingPlanStyle of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<TrainingPlanAppearance>()
          ?.style ??
      TrainingPlanStyle.rhythm;

  @override
  bool updateShouldNotify(TrainingPlanAppearance oldWidget) =>
      style != oldWidget.style;
}

class TrainingPlanInk {
  const TrainingPlanInk({
    required this.canvas,
    required this.paper,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.hero,
    required this.onHero,
    required this.highlight,
    required this.onHighlight,
  });

  final Color canvas, paper, ink, muted, line, accent, onAccent;
  final Color hero, onHero, highlight, onHighlight;

  static TrainingPlanInk of(BuildContext context) => forStyle(
    TrainingPlanAppearance.of(context),
    Theme.of(context).brightness,
  );

  static TrainingPlanInk forStyle(
    TrainingPlanStyle style,
    Brightness brightness,
  ) {
    final dark = brightness == Brightness.dark;
    return switch (style) {
      TrainingPlanStyle.readout => const TrainingPlanInk(
        canvas: Color(0xff161815),
        paper: Color(0xff1b1d19),
        ink: Color(0xfff6f6f0),
        muted: Color(0xffbfc3b8),
        line: Color(0xff42453e),
        accent: Color(0xffff7136),
        onAccent: Color(0xff161711),
        hero: Color(0xff1b1d19),
        onHero: Color(0xfff6f6f0),
        highlight: Color(0xffff7136),
        onHighlight: Color(0xff161711),
      ),
      TrainingPlanStyle.rhythm => TrainingPlanInk(
        canvas: dark ? const Color(0xff10221c) : const Color(0xfff0f5ef),
        paper: dark ? const Color(0xff1a332a) : Colors.white,
        ink: dark ? const Color(0xffedf8ed) : const Color(0xff143e34),
        muted: dark ? const Color(0xffb2ccc0) : const Color(0xff546e64),
        line: dark ? const Color(0xff496a5d) : const Color(0xffd9e4da),
        accent: dark ? const Color(0xff92d8b9) : const Color(0xff075b48),
        onAccent: dark ? const Color(0xff103226) : Colors.white,
        hero: const Color(0xff075b48),
        onHero: Colors.white,
        highlight: const Color(0xffe5f76c),
        onHighlight: const Color(0xff143e34),
      ),
      TrainingPlanStyle.journal => TrainingPlanInk(
        canvas: dark ? const Color(0xff201f1b) : const Color(0xfffbfbf8),
        paper: dark ? const Color(0xff292823) : const Color(0xfffbfbf8),
        ink: dark ? const Color(0xfff5f2e7) : const Color(0xff20221f),
        muted: dark ? const Color(0xffc3bfb1) : const Color(0xff555951),
        line: dark ? const Color(0xff615e51) : const Color(0xffd2d5cd),
        accent: dark ? const Color(0xfff49f89) : const Color(0xffa92d20),
        onAccent: dark ? const Color(0xff31140f) : Colors.white,
        hero: dark ? const Color(0xff292823) : const Color(0xfffbfbf8),
        onHero: dark ? const Color(0xfff5f2e7) : const Color(0xff20221f),
        highlight: dark ? const Color(0xfff49f89) : const Color(0xffa92d20),
        onHighlight: dark ? const Color(0xff31140f) : Colors.white,
      ),
    };
  }
}
