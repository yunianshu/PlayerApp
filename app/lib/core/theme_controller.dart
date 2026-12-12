import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

/// 主题模式：自动，或固定使用一套全局主题。
enum AppThemeMode {
  auto,
  light,
  dark,
  editorial,
  readout,
  rhythm,
  journal,
  alpine,
  harbor,
  clay,
  blueprint,
  stopwatch,
  dusk,
  press,
  citrus,
  metro,
  plum,
}

enum ThemeGroup {
  original('经典主题'),
  outdoors('训练与户外'),
  night('夜间仪表'),
  paper('纸面与日常');

  const ThemeGroup(this.label);
  final String label;
}

/// 实际生效的视觉主题。Material 只认 light/dark，每套主题自带明暗。
enum AppThemeStyle {
  light('清透玻璃', '雾白、靛紫与薄荷青，明亮清爽', Icons.blur_on_outlined),
  dark('高燃运动', '炭黑与珊瑚橙，适合夜间', Icons.local_fire_department_outlined),
  editorial('编辑风', '奶油纸面、墨色与荧光绿', Icons.article_outlined),
  readout('起跑读数', '石墨底、运动橙与刻度读数', Icons.speed_outlined),
  rhythm('周节奏', '薄荷绿、松绿与本周跑量', Icons.bar_chart_rounded),
  journal('训练手账', '米白纸张、朱红批注与楷体标题', Icons.menu_book_outlined),
  alpine(
    '山野测绘',
    '沿里程阶梯查看每次跑步',
    Icons.landscape_outlined,
    ThemeGroup.outdoors,
    'rhythm',
  ),
  harbor(
    '港湾航图',
    '切换跑前跑后，按动作照片选课',
    Icons.sailing_outlined,
    ThemeGroup.outdoors,
    'light',
  ),
  clay(
    '红土跑道',
    '从跑道看周目标，进入跑前准备',
    Icons.directions_run_outlined,
    ThemeGroup.outdoors,
    'dark',
  ),
  blueprint(
    '工程蓝图',
    '在参数表里比较距离、用时与配速',
    Icons.grid_on_outlined,
    ThemeGroup.night,
    'readout',
  ),
  stopwatch(
    '琥珀秒表',
    '从秒表正中开始热身跟练',
    Icons.timer_outlined,
    ThemeGroup.night,
    'readout',
  ),
  dusk(
    '紫暮夜跑',
    '按开跑时段翻看晨跑和晚跑',
    Icons.nights_stay_outlined,
    ThemeGroup.night,
    'dark',
  ),
  press(
    '铅印晨报',
    '阅读本周头版，点开最长的一跑',
    Icons.newspaper_outlined,
    ThemeGroup.paper,
    'editorial',
  ),
  citrus(
    '柑橘晨光',
    '按里程刻度看每次跑步的贡献',
    Icons.wb_sunny_outlined,
    ThemeGroup.paper,
    'rhythm',
  ),
  metro(
    '都市导视',
    '跟着站牌直达日历、课程和周目标',
    Icons.subway_outlined,
    ThemeGroup.paper,
    'light',
  ),
  plum(
    '梅色花笺',
    '翻开今天的课表与训练手记',
    Icons.local_florist_outlined,
    ThemeGroup.paper,
    'journal',
  );

  const AppThemeStyle(
    this.label,
    this.summary,
    this.icon, [
    this.group = ThemeGroup.original,
    this._launcherAlias,
  ]);

  final ThemeGroup group;
  final String? _launcherAlias;

  /// The six registered native launcher aliases are independent of the in-app theme.
  String get launcherKey => _launcherAlias ?? name;

  /// 主题名（i18n key）。
  final String label;

  /// 一句话说明（i18n key）。
  final String summary;

  final IconData icon;

  /// 自动模式在 6:00–19:00 使用清透玻璃，其余时间使用高燃运动。
  static AppThemeStyle get byTimeOfDay {
    final h = DateTime.now().hour;
    return (h >= 6 && h < 19) ? AppThemeStyle.light : AppThemeStyle.dark;
  }
}

class ThemeController extends ChangeNotifier {
  static const _key = 'theme_mode';

  /// 训练计划页曾单独保存一套外观。六套主题合并后这个键不再参与显示。
  static const legacyTrainingKey = 'training_plan_appearance';

  AppThemeMode mode = AppThemeMode.auto;

  /// 升级后读到与当前主题不同的旧训练外观时，保存它的名称供界面提示一次。
  /// 界面显示后调用 [clearLegacyNotice]。
  String? _legacyNotice;

  /// auto 模式下每分钟检查一次昼夜切换，跨过 6/19 点时自动换肤。
  Timer? _autoTimer;
  AppThemeStyle? _lastAutoStyle;

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 2),
      );
      final v = sp.getString(_key);
      mode = AppThemeMode.values.firstWhere(
        (m) => m.name == v,
        orElse: () => AppThemeMode.auto,
      );
      _retireLegacyTrainingAppearance(sp);
    } on Object {
      // 损坏/不可用/迟迟无响应的偏好不能阻塞冷启动，保留当前默认主题。
    }
    _syncAutoTimer();
    notifyListeners();
  }

  Future<void> setMode(AppThemeMode m) async {
    mode = m;
    _syncAutoTimer();
    notifyListeners();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_key, m.name);
  }

  /// 全局主题优先。旧训练外观只用来提示用户去哪里找回它。
  void _retireLegacyTrainingAppearance(SharedPreferences sp) {
    final legacy = sp.get(legacyTrainingKey);
    if (legacy is! String) return;
    try {
      unawaited(sp.remove(legacyTrainingKey));
    } on Object {
      // 清理失败不影响主题；下次启动会再试一次。
    }
    final style = AppThemeStyle.values
        .where((s) => s.name == legacy)
        .firstOrNull;
    if (style != null && style != effectiveStyle) _legacyNotice = style.label;
  }

  String? get legacyNotice => _legacyNotice;

  void clearLegacyNotice() {
    if (_legacyNotice == null) return;
    _legacyNotice = null;
    notifyListeners();
  }

  void _syncAutoTimer() {
    if (mode != AppThemeMode.auto) {
      _autoTimer?.cancel();
      _autoTimer = null;
      _lastAutoStyle = null;
      return;
    }
    _lastAutoStyle = effectiveStyle;
    _autoTimer ??= Timer.periodic(const Duration(minutes: 1), (_) {
      final style = effectiveStyle;
      if (style != _lastAutoStyle) {
        _lastAutoStyle = style;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  /// 当前实际生效的视觉主题。
  AppThemeStyle get effectiveStyle => switch (mode) {
    AppThemeMode.auto => AppThemeStyle.byTimeOfDay,
    _ => AppThemeStyle.values.byName(mode.name),
  };

  /// 当前实际生效的调色板。
  AppPalette get effectivePalette => AppPalette.of(effectiveStyle);

  /// 交给 MaterialApp 的明暗模式。
  ThemeMode get materialThemeMode =>
      effectivePalette.isDarkSurface ? ThemeMode.dark : ThemeMode.light;

  bool get isEditorial => effectiveStyle == AppThemeStyle.editorial;
}

/// 快捷访问当前调色板。
extension ThemeControllerPalette on ThemeController {
  AppPalette get palette => effectivePalette;
}
