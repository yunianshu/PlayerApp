import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'theme_controller.dart';

part 'theme_collection.dart';

/// 全局圆角默认值：只用于 const 构造等拿不到主题的位置。
/// 能拿到 AppPalette 的地方一律用 c.radius / c.chipRadius。
abstract final class AppRadius {
  static const double sm = 8; // 小元素：chip、输入块、小色块
  static const double md = 12; // 卡片、按钮、列表块
  static const double lg = 16; // 底部弹层顶部圆角
}

/// Shared dimensions from the RunTrail mobile and tablet layouts (logical px).
abstract final class AppLayout {
  static const double gutter = 20;
  static const double inset = 16;
  static const double sectionGap = 24;
  static const double touchTarget = 48;
  static const double contentWidth = 760;
}

/// 卡片的分层方式：柔和投影 / 发丝线 / 无边平面。
enum CardLook { shadow, hairline, flat }

/// 底部导航：悬浮磨砂胶囊 / 悬浮墨色胶囊 / 通栏下划线 / 通栏胶囊选中 / 通栏纯文字。
enum NavLook { glass, ink, underline, pill, text }

/// 主按钮填充：强调色加深渐变 / 强调色实心 / 墨色实心。
enum ButtonLook { gradient, solid, ink }

/// 列表行行首：圆形图标底 / 圆点 / 日期。
enum RowLeading { iconCircle, dot, date }

/// 主卡上的标志性纹样。
enum HeroOrnament { none, arc, track, contour, grid, lanes }

/// 各套主题共享同一份课表，分别以主卡、刻度读数或日记日期组织信息。
enum TrainingLayout { card, readout, journal }

/// 主卡里的指标：环形 / 无框文字 / 色块 / 竖线分栏。
enum HeroStatLook { rings, plain, boxed, ruled }

/// 主卡的进度表达：进度条 / 刻度尺 / 不显示。
enum HeroProgress { bar, ruler, none }

/// 全局主题的配色、材质、字体与形状令牌。
/// 页面只读取这里的令牌，不判断当前是哪套主题。
class AppPalette {
  final Color bg, surface, surface2;
  final Color accent, accent2, accentDeep;
  final Color textPrimary, textSecondary, textMuted;
  final Color danger, dangerSoft, dangerStroke;
  final Color stroke, divider, tabbarBg;
  final Color onAccent, onAccent2, glow;
  final Color accentSoft, accentStroke, accentArea;
  final Color mapA, mapB, mapLine, chipBg;
  final Color heroA, heroB, heroChip;
  final Color calMid, calLow, indicator, progressTrack, cardShadow;

  // —— 结构令牌 ——
  final AppThemeStyle style;
  final TrainingLayout trainingLayout;
  final bool usesCourseAtlas;
  final double radius, chipRadius, barRadius;
  final double? heroRadius;
  final CardLook cardLook;
  final NavLook navLook;
  final ButtonLook buttonLook;
  final RowLeading rowLeading;
  final HeroOrnament heroOrnament;
  final bool hasKicker;

  // —— 分段控件逐项描边；「今天」用色块标签而不只是换色 ——
  final bool segmentedOutline, todayStamp;

  /// 起跑读数的眉题前置一个橙色圆点；周节奏的选中项用淡色底而不是实心填充。
  final bool kickerDot, tintedSelection;

  /// 强调色能否直接画在纸面上当文字或细线用。编辑风的荧光绿在米纸上
  /// 对比不足，纸面上的操作改用墨色，强调卡改为墨底。
  final bool accentOnPaper;

  /// 纸面上文字与图标专用的强调色。清透玻璃的靛紫在雾白底上做小字差一点
  /// 对比，文字用深一档的同色相；填充与图形仍用 [accent]。
  final Color? actionInk;

  // —— 主卡构图 ——
  final HeroStatLook heroStatLook;
  final HeroProgress heroProgress;

  /// 展示数字的基准字号。
  final double displaySize;

  /// 主卡进度条的轨道与填充。渐变主卡用白色填充，其余用强调色。
  final Color? heroTrack, heroBarColor;

  /// 柱图里非当前柱的透明度。深色底与纸面上的柱子需要更实才看得清。
  final double barMuted;

  // —— 强调色实心填充上的内容色；onAccent 只用于主按钮填充 ——
  final Color onAccentSolid;

  // —— 标记「今天 / 当前」——
  final Color highlight, onHighlight;

  // —— 主卡：文字、边线与光晕 ——
  final Color heroInk, heroMuted, heroAccent, heroChipInk;
  final Color? heroBorder, heroRule, heroChipBorder;
  final bool heroGlow;
  final double heroLabelSpacing;

  // —— 字体 ——
  final String? bodyFont;
  final String? titleFont;
  final List<String>? titleFontFallback;
  final String? numberFont;
  final List<String>? numberFontFallback;
  final double numberLetterSpacing;
  final String? displayFont;
  final List<String>? displayFontFallback;
  final bool displayItalic;
  final double displayLetterSpacing;
  final String? kickerFont;
  final double kickerSize, kickerSpacing;
  final Color kickerColor;

  // —— 底部导航中央的开跑按钮 ——
  final double startRadius;
  final bool startGradient, startGlow;
  final Color startColor, startInk;

  // —— 编辑风 / 起跑读数 / 训练手账：反色面 ——
  final Color inverseSurface, onInverse, onInverseAccent;
  final Color heroC, barColor, ringA, ringB;

  /// 训练计划页三段导航的标签。
  final List<String> trainingNavLabels;

  const AppPalette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.accent,
    required this.accent2,
    required this.accentDeep,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.danger,
    required this.dangerSoft,
    required this.dangerStroke,
    required this.stroke,
    required this.divider,
    required this.tabbarBg,
    required this.onAccent,
    required this.onAccent2,
    required this.glow,
    required this.accentSoft,
    required this.accentStroke,
    required this.accentArea,
    required this.mapA,
    required this.mapB,
    required this.mapLine,
    required this.chipBg,
    required this.heroA,
    required this.heroB,
    required this.heroChip,
    required this.calMid,
    required this.calLow,
    required this.indicator,
    required this.progressTrack,
    required this.cardShadow,
    required this.inverseSurface,
    required this.onInverse,
    required this.onInverseAccent,
    required this.heroC,
    required this.barColor,
    required this.ringA,
    required this.ringB,
    required this.style,
    this.trainingLayout = TrainingLayout.card,
    this.usesCourseAtlas = false,
    required this.radius,
    required this.chipRadius,
    required this.barRadius,
    required this.cardLook,
    required this.navLook,
    required this.buttonLook,
    required this.rowLeading,
    required this.onAccentSolid,
    required this.highlight,
    required this.onHighlight,
    required this.heroInk,
    required this.heroMuted,
    required this.heroAccent,
    required this.heroChipInk,
    required this.heroGlow,
    required this.heroLabelSpacing,
    required this.numberLetterSpacing,
    required this.displayItalic,
    required this.displayLetterSpacing,
    required this.kickerSize,
    required this.kickerSpacing,
    required this.kickerColor,
    required this.startRadius,
    required this.startGradient,
    required this.startGlow,
    required this.startColor,
    required this.startInk,
    this.heroRadius,
    this.heroOrnament = HeroOrnament.none,
    this.hasKicker = false,
    this.heroBorder,
    this.heroRule,
    this.heroChipBorder,
    this.segmentedOutline = false,
    this.todayStamp = false,
    this.kickerDot = false,
    this.tintedSelection = false,
    this.accentOnPaper = true,
    this.actionInk,
    this.heroStatLook = HeroStatLook.boxed,
    this.heroProgress = HeroProgress.bar,
    this.displaySize = 56,
    this.heroTrack,
    this.heroBarColor,
    this.barMuted = 0.45,
    this.bodyFont,
    this.titleFont,
    this.titleFontFallback,
    this.numberFont,
    this.numberFontFallback,
    this.displayFont,
    this.displayFontFallback,
    this.kickerFont,
    this.trainingNavLabels = const ['今日', '全部', '周计划'],
  });

  static const _darkStyles = {
    AppThemeStyle.dark,
    AppThemeStyle.readout,
    AppThemeStyle.blueprint,
    AppThemeStyle.stopwatch,
    AppThemeStyle.dusk,
  };
  static const _cjk = ['Noto Sans SC'];

  /// 顺序与选择器一致，已有六套主题保留原位置。
  static final List<AppPalette> values = List.unmodifiable([
    light, dark, editorial, readout, rhythm, journal, ..._collectionPalettes,
  ]);

  static AppPalette of(AppThemeStyle style) => values[style.index];

  /// 按 Material 主题反查调色板。没有 ThemeController 的场景（独立的页面测试、
  /// 从旧入口打开的 AI 计划页）用它兜底：先看明暗，再按页面背景色对号。
  static AppPalette fromThemeData(ThemeData theme) {
    return values.firstWhere(
      (p) => p.brightness == theme.brightness && p.bg == theme.scaffoldBackgroundColor,
      orElse: () => theme.brightness == Brightness.dark ? dark : light,
    );
  }

  // —— 身份（仅供主题模块与测试使用，页面不要据此分支）——

  bool get isEditorial => style == AppThemeStyle.editorial;
  bool get isDark => style == AppThemeStyle.dark;
  bool get isLight => style == AppThemeStyle.light;

  /// 底色是深色：决定状态栏图标、Material 明暗基线等。
  bool get isDarkSurface => _darkStyles.contains(style);

  Brightness get brightness =>
      isDarkSurface ? Brightness.dark : Brightness.light;

  // —— 派生令牌 ——

  /// 纸面上的操作与强调文字。强调色画在纸面上不够清楚时改用墨色；
  /// 清透玻璃用深一档的靛紫。
  Color get actionForeground => !accentOnPaper
      ? textPrimary
      : (actionInk ?? accent);

  /// 通栏胶囊导航里选中项的底色；悬浮导航不垫底色时为全透明。
  Color get navSelectedFill => switch (navLook) {
    NavLook.pill => accentSoft,
    NavLook.glass when cardLook == CardLook.shadow => surface,
    _ => const Color(0x00000000),
  };

  /// 直角主题：卡片圆角不超过 4（起跑读数、训练手账）。
  bool get sharp => radius <= 4;

  /// 底部弹层的顶部圆角。
  double get sheetRadius => radius >= AppRadius.md ? AppRadius.lg : radius;

  /// 主按钮填充色与前景；渐变外观的填充见 [buttonGradient]。
  Color get buttonFill =>
      buttonLook == ButtonLook.ink ? inverseSurface : accent;

  /// 实心主按钮上的内容。珊瑚橙实心配深字才够对比，渐变主按钮另见 [onButtonGradient]。
  Color get onButtonFill =>
      buttonLook == ButtonLook.ink ? onInverse : onAccentSolid;

  /// 加深渐变主按钮上的内容：高燃运动的珊瑚橙加深后配白字。
  Color get onButtonGradient =>
      buttonLook == ButtonLook.ink ? onInverse : onAccent;

  /// Material 主色：开关、进度、输入焦点与实心按钮使用它。
  Color get materialPrimary =>
      buttonLook == ButtonLook.ink ? buttonFill : accent;

  Color get onMaterialPrimary =>
      buttonLook == ButtonLook.ink ? onButtonFill : onAccentSolid;

  double get heroCorner => heroRadius ?? radius;

  /// 卡片内小色块（图标底、输入块）的填充。
  Color get tileFill => surface2;

  /// 卡片内进度条与图表的轨道色。
  Color get track => cardLook == CardLook.shadow ? surface2 : progressTrack;

  /// 底部导航未选中项的颜色。
  Color get navInactive => switch (navLook) {
    NavLook.ink => Color.lerp(onInverse, inverseSurface, 0.45)!,
    _ => textMuted,
  };

  /// 白天「清透玻璃」：雾白 + 靛蓝紫 + 薄荷青，白卡柔和投影，磨砂导航。
  static const light = AppPalette(
    style: AppThemeStyle.light,
    bg: Color(0xFFEDEFF8),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF0F2F9),
    accent: Color(0xFF5E5CE6),
    accent2: Color(0xFF3DD8D0),
    accentDeep: Color(0xFF8B89E8),
    actionInk: Color(0xFF5753E0),
    textPrimary: Color(0xFF1C1C2E),
    textSecondary: Color(0xFF5E6377),
    textMuted: Color(0xFF606579),
    danger: Color(0xFFC43A2B),
    dangerSoft: Color(0xFFFBEAE8),
    dangerStroke: Color(0xFFF3C6C0),
    stroke: Color(0xFFE7EAF3),
    divider: Color(0xFFEEF0F6),
    tabbarBg: Color(0xD9FFFFFF),
    onAccent: Color(0xFFFFFFFF),
    onAccent2: Color(0xCCFFFFFF),
    glow: Color(0x555E5CE6),
    accentSoft: Color(0x1F5E5CE6),
    accentStroke: Color(0x445E5CE6),
    accentArea: Color(0x1A5E5CE6),
    mapA: Color(0xFFE9ECF5),
    mapB: Color(0xFFF4F5FA),
    mapLine: Color(0xFFDFE3EE),
    chipBg: Color(0xF2FFFFFF),
    heroA: Color(0xFF6556E8),
    heroB: Color(0xFF786BE7),
    heroC: Color(0xFF4EA9D8),
    // 主卡色块用深色玻璃而不是磨砂白：渐变亮端上，白字压在白雾块里对比不足。
    heroChip: Color(0x611C1C2E),
    calMid: Color(0xFFA5A3EE),
    calLow: Color(0xFFD9DAF5),
    indicator: Color(0xFFC9CEDC),
    progressTrack: Color(0x33FFFFFF),
    cardShadow: Color(0x121C1C2E),
    inverseSurface: Color(0xFF1C1C2E),
    onInverse: Color(0xFFFFFFFF),
    onInverseAccent: Color(0xFF5E5CE6),
    barColor: Color(0xFF8B89E8),
    ringA: Color(0xFF3DD8D0),
    ringB: Color(0xFFFFE066),
    radius: AppRadius.md,
    chipRadius: AppRadius.sm,
    barRadius: 6,
    cardLook: CardLook.shadow,
    navLook: NavLook.glass,
    buttonLook: ButtonLook.gradient,
    rowLeading: RowLeading.iconCircle,
    onAccentSolid: Color(0xFFFFFFFF),
    highlight: Color(0xFF5E5CE6),
    onHighlight: Color(0xFFFFFFFF),
    heroInk: Color(0xFFFFFFFF),
    heroMuted: Color(0xF2FFFFFF),
    heroAccent: Color(0xFFFFFFFF),
    heroChipInk: Color(0xFFFFFFFF),
    heroGlow: true,
    heroLabelSpacing: 0.5,
    heroOrnament: HeroOrnament.arc,
    heroStatLook: HeroStatLook.rings,
    heroBarColor: Color(0xFFFFFFFF),
    displaySize: 64,
    numberLetterSpacing: -2,
    displayLetterSpacing: -2,
    displayItalic: false,
    kickerSize: 9,
    kickerSpacing: 2,
    kickerColor: Color(0xFF5E6377),
    startRadius: 29,
    startGradient: true,
    startGlow: true,
    startColor: Color(0xFF5E5CE6),
    startInk: Color(0xFFFFFFFF),
  );

  /// 夜间「高燃运动」：炭黑 + 珊瑚橙红，三级面板与发丝描边，不用投影。
  static const dark = AppPalette(
    style: AppThemeStyle.dark,
    bg: Color(0xFF101014),
    surface: Color(0xFF1C1B22),
    surface2: Color(0xFF26252E),
    accent: Color(0xFFFF6B4A),
    accent2: Color(0xFFE8503F),
    accentDeep: Color(0xFFFF8F6E),
    textPrimary: Color(0xFFF5F2EE),
    textSecondary: Color(0xFFA09AA8),
    textMuted: Color(0xFF97919D),
    danger: Color(0xFFFF5A5A),
    dangerSoft: Color(0xFF331616),
    dangerStroke: Color(0x55FF5A5A),
    stroke: Color(0xFF26252E),
    divider: Color(0xFF24232C),
    tabbarBg: Color(0xFF1C1B22),
    onAccent: Color(0xFFFFFFFF),
    onAccent2: Color(0xB3FFFFFF),
    glow: Color(0x55FF6B4A),
    accentSoft: Color(0x26FF6B4A),
    accentStroke: Color(0x55FF6B4A),
    accentArea: Color(0x2EFF6B4A),
    mapA: Color(0xFF1A1921),
    mapB: Color(0xFF121118),
    mapLine: Color(0xFF23222B),
    chipBg: Color(0xE6121118),
    heroA: Color(0xFF1C1B22),
    heroB: Color(0xFF1C1B22),
    heroC: Color(0xFF1C1B22),
    heroChip: Color(0xFF26252E),
    calMid: Color(0x99FF6B4A),
    calLow: Color(0x55FF6B4A),
    indicator: Color(0xFF2A2833),
    progressTrack: Color(0xFF26252E),
    cardShadow: Color(0x00000000),
    inverseSurface: Color(0xFF26252E),
    onInverse: Color(0xFFF5F2EE),
    onInverseAccent: Color(0xFFFF6B4A),
    barColor: Color(0xFFFF8F6E),
    ringA: Color(0xFF3DD8D0),
    ringB: Color(0xFFFFE066),
    radius: AppRadius.md,
    chipRadius: AppRadius.sm,
    barRadius: 4,
    cardLook: CardLook.hairline,
    navLook: NavLook.glass,
    buttonLook: ButtonLook.gradient,
    rowLeading: RowLeading.iconCircle,
    onAccentSolid: Color(0xFF101014),
    highlight: Color(0xFFFF6B4A),
    onHighlight: Color(0xFF101014),
    heroInk: Color(0xFFF5F2EE),
    heroMuted: Color(0xFFFF8F6E),
    heroAccent: Color(0xFFFF6B4A),
    heroChipInk: Color(0xFFF5F2EE),
    heroBorder: Color(0xFF26252E),
    heroGlow: false,
    heroLabelSpacing: 3,
    heroStatLook: HeroStatLook.plain,
    heroProgress: HeroProgress.none,
    displaySize: 80,
    displayFont: 'Barlow Condensed',
    numberLetterSpacing: -1,
    displayItalic: true,
    displayLetterSpacing: 0,
    kickerSize: 10,
    kickerSpacing: 3,
    kickerColor: Color(0xFFFF8F6E),
    startRadius: 29,
    startGradient: false,
    startGlow: true,
    startColor: Color(0xFFFF6B4A),
    startInk: Color(0xFF101014),
  );

  /// 「编辑风」：奶油纸面 + 墨色 + 荧光绿，发丝边框、无阴影、衬线数字。
  static const editorial = AppPalette(
    style: AppThemeStyle.editorial,
    bg: Color(0xFFF4F1E8),
    surface: Color(0xFFF4F1E8),
    surface2: Color(0xFFEFEBDD),
    accent: Color(0xFFB8E62E),
    accent2: Color(0xFFB8E62E),
    accentDeep: Color(0xFF8A8878),
    textPrimary: Color(0xFF14150F),
    textSecondary: Color(0xFF5F5D55),
    textMuted: Color(0xFF6E6A5B),
    danger: Color(0xFFB53425),
    dangerSoft: Color(0xFFFBEAE8),
    dangerStroke: Color(0xFFF3C6C0),
    stroke: Color(0xFFD8D4C4),
    divider: Color(0xFFE4E0D2),
    tabbarBg: Color(0xFF14150F),
    onAccent: Color(0xFF14150F),
    onAccent2: Color(0xCC14150F),
    glow: Color(0x00000000),
    accentSoft: Color(0x20B8E62E),
    accentStroke: Color(0x55B8E62E),
    accentArea: Color(0x1AB8E62E),
    mapA: Color(0xFFEFEBDD),
    mapB: Color(0xFFE4E0D2),
    mapLine: Color(0xFFD8D4C4),
    chipBg: Color(0xFFF4F1E8),
    // 编辑风的主位主卡是墨底：荧光绿在墨上才够清楚。
    heroA: Color(0xFF14150F),
    heroB: Color(0xFF14150F),
    heroC: Color(0xFF14150F),
    heroChip: Color(0x00000000),
    calMid: Color(0xFFB8E62E),
    calLow: Color(0xFFE4E0D2),
    indicator: Color(0xFFD8D4C4),
    progressTrack: Color(0xFFD8D4C4),
    cardShadow: Color(0x00000000),
    inverseSurface: Color(0xFF14150F),
    onInverse: Color(0xFFF4F1E8),
    onInverseAccent: Color(0xFFB8E62E),
    barColor: Color(0xFF14150F),
    ringA: Color(0xFF14150F),
    ringB: Color(0xFF8A8878),
    radius: AppRadius.md,
    chipRadius: AppRadius.sm,
    barRadius: 2,
    cardLook: CardLook.hairline,
    navLook: NavLook.ink,
    buttonLook: ButtonLook.ink,
    rowLeading: RowLeading.dot,
    onAccentSolid: Color(0xFF14150F),
    highlight: Color(0xFFB8E62E),
    onHighlight: Color(0xFF14150F),
    heroInk: Color(0xFFF4F1E8),
    heroMuted: Color(0xB3F4F1E8),
    heroAccent: Color(0xFFB8E62E),
    heroChipInk: Color(0xFFF4F1E8),
    heroChipBorder: Color(0x40F4F1E8),
    accentOnPaper: false,
    heroTrack: Color(0x33F4F1E8),
    displaySize: 52,
    heroGlow: false,
    heroLabelSpacing: 0,
    hasKicker: true,
    bodyFont: 'Noto Sans SC',
    titleFont: 'Playfair Display',
    titleFontFallback: _cjk,
    numberFont: 'Playfair Display',
    numberFontFallback: _cjk,
    numberLetterSpacing: 0,
    displayFont: 'Playfair Display',
    displayFontFallback: _cjk,
    displayItalic: false,
    displayLetterSpacing: 0,
    kickerFont: 'Inter',
    kickerSize: 9,
    kickerSpacing: 2,
    kickerColor: Color(0xFF5F5D55),
    startRadius: 29,
    startGradient: false,
    startGlow: false,
    startColor: Color(0xFFB8E62E),
    startInk: Color(0xFF14150F),
  );

  /// 「起跑读数」：石墨底 + 运动橙 + 鼠尾草绿，刻度读数，直角平面。
  static const readout = AppPalette(
    style: AppThemeStyle.readout,
    trainingLayout: TrainingLayout.readout,
    bg: Color(0xFF161815),
    surface: Color(0xFF1B1D19),
    surface2: Color(0xFF242720),
    accent: Color(0xFFFF7136),
    accent2: Color(0xFF889964),
    accentDeep: Color(0xFFFFA780),
    textPrimary: Color(0xFFF6F6F0),
    textSecondary: Color(0xFFC7CBC0),
    textMuted: Color(0xFFA3A89C),
    danger: Color(0xFFFF7A6E),
    dangerSoft: Color(0xFF3A1F1B),
    dangerStroke: Color(0x66FF7A6E),
    stroke: Color(0xFF42453E),
    divider: Color(0xFF2C2F28),
    tabbarBg: Color(0xFF161815),
    onAccent: Color(0xFF161711),
    onAccent2: Color(0xB3161711),
    glow: Color(0x00000000),
    accentSoft: Color(0x1FFF7136),
    accentStroke: Color(0x55FF7136),
    accentArea: Color(0x14FF7136),
    mapA: Color(0xFF1B1D19),
    mapB: Color(0xFF141613),
    mapLine: Color(0xFF2C2F28),
    chipBg: Color(0xFF1B1D19),
    heroA: Color(0xFF1B1D19),
    heroB: Color(0xFF1B1D19),
    heroC: Color(0xFF1B1D19),
    heroChip: Color(0xFF242720),
    calMid: Color(0xFFB3502A),
    calLow: Color(0xFF3A2A20),
    indicator: Color(0xFF42453E),
    progressTrack: Color(0xFF2C2F28),
    cardShadow: Color(0x00000000),
    inverseSurface: Color(0xFFF6F6F0),
    onInverse: Color(0xFF161815),
    onInverseAccent: Color(0xFFB8430F),
    barColor: Color(0xFF889964),
    ringA: Color(0xFFFF7136),
    ringB: Color(0xFFFFD866),
    radius: 4,
    chipRadius: 2,
    barRadius: 1,
    cardLook: CardLook.hairline,
    navLook: NavLook.underline,
    buttonLook: ButtonLook.solid,
    rowLeading: RowLeading.date,
    onAccentSolid: Color(0xFF161711),
    highlight: Color(0xFFFF7136),
    onHighlight: Color(0xFF161711),
    heroInk: Color(0xFFF6F6F0),
    heroMuted: Color(0xFFC7CBC0),
    heroAccent: Color(0xFFFF7136),
    heroChipInk: Color(0xFFF6F6F0),
    heroBorder: Color(0xFF42453E),
    heroGlow: false,
    heroLabelSpacing: 1.5,
    heroOrnament: HeroOrnament.track,
    heroStatLook: HeroStatLook.boxed,
    heroProgress: HeroProgress.ruler,
    barMuted: 0.7,
    displaySize: 88,
    hasKicker: true,
    kickerDot: true,
    numberFont: 'Barlow Condensed',
    numberFontFallback: _cjk,
    numberLetterSpacing: 0,
    displayFont: 'Barlow Condensed',
    displayFontFallback: _cjk,
    displayItalic: false,
    displayLetterSpacing: 0,
    kickerFont: 'Barlow Condensed',
    kickerSize: 13,
    kickerSpacing: 1.5,
    kickerColor: Color(0xFFFF7136),
    startRadius: 4,
    startGradient: false,
    startGlow: false,
    startColor: Color(0xFFFF7136),
    startInk: Color(0xFF161711),
    trainingNavLabels: ['今日训练', '全部安排', '周计划'],
  );

  /// 「周节奏」：薄荷场地 + 白色圆角纸卡 + 深绿，柠檬黄绿只标「今天」。
  static const rhythm = AppPalette(
    style: AppThemeStyle.rhythm,
    bg: Color(0xFFF0F5EF),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFE3EEE6),
    accent: Color(0xFF075B48),
    accent2: Color(0xFF92D8B9),
    accentDeep: Color(0xFF2E8F76),
    textPrimary: Color(0xFF143E34),
    textSecondary: Color(0xFF4B665C),
    textMuted: Color(0xFF526C62),
    danger: Color(0xFFB53425),
    dangerSoft: Color(0xFFFBEAE8),
    dangerStroke: Color(0xFFF3C6C0),
    stroke: Color(0xFFD9E4DA),
    divider: Color(0xFFE6EFE8),
    tabbarBg: Color(0xFFFFFFFF),
    onAccent: Color(0xFFFFFFFF),
    onAccent2: Color(0xFFCDEADD),
    glow: Color(0x00000000),
    accentSoft: Color(0x17075B48),
    accentStroke: Color(0x4D075B48),
    accentArea: Color(0x14075B48),
    mapA: Color(0xFFF0F5EF),
    mapB: Color(0xFFE4EEE6),
    mapLine: Color(0xFFD9E4DA),
    chipBg: Color(0xF2FFFFFF),
    heroA: Color(0xFF075B48),
    heroB: Color(0xFF075B48),
    heroC: Color(0xFF075B48),
    heroChip: Color(0x26FFFFFF),
    calMid: Color(0xFF5FB89C),
    calLow: Color(0xFFD5E8DB),
    indicator: Color(0xFFC9DCD1),
    progressTrack: Color(0xFFD9E4DA),
    cardShadow: Color(0x00000000),
    inverseSurface: Color(0xFF075B48),
    onInverse: Color(0xFFFFFFFF),
    onInverseAccent: Color(0xFFE5F76C),
    barColor: Color(0xFF075B48),
    ringA: Color(0xFF92D8B9),
    ringB: Color(0xFFE5F76C),
    radius: 16,
    heroRadius: 17,
    chipRadius: 10,
    barRadius: 5,
    cardLook: CardLook.flat,
    navLook: NavLook.pill,
    buttonLook: ButtonLook.solid,
    rowLeading: RowLeading.iconCircle,
    onAccentSolid: Color(0xFFFFFFFF),
    highlight: Color(0xFFE5F76C),
    onHighlight: Color(0xFF143E34),
    heroInk: Color(0xFFFFFFFF),
    heroMuted: Color(0xFFE2F7EF),
    heroAccent: Color(0xFFFFFFFF),
    heroChipInk: Color(0xFFFFFFFF),
    heroGlow: false,
    heroLabelSpacing: 0,
    todayStamp: true,
    displaySize: 56,
    heroTrack: Color(0x33FFFFFF),
    barMuted: 0.55,
    tintedSelection: true,
    numberFont: 'Inter',
    numberFontFallback: _cjk,
    numberLetterSpacing: -0.5,
    displayFont: 'Inter',
    displayFontFallback: _cjk,
    displayItalic: false,
    displayLetterSpacing: -1,
    kickerSize: 10,
    kickerSpacing: 1,
    kickerColor: Color(0xFF4B665C),
    startRadius: 14,
    startGradient: false,
    startGlow: false,
    startColor: Color(0xFF075B48),
    startInk: Color(0xFFFFFFFF),
    trainingNavLabels: ['每日', '全部', '每周'],
  );

  /// 「训练手账」：米白纸张 + 墨色 + 朱红批注，横线分节，楷体标题。
  static const journal = AppPalette(
    style: AppThemeStyle.journal,
    trainingLayout: TrainingLayout.journal,
    bg: Color(0xFFF4F4EE),
    surface: Color(0xFFFBFBF8),
    surface2: Color(0xFFECEDE6),
    accent: Color(0xFFA92D20),
    accent2: Color(0xFFD0604F),
    accentDeep: Color(0xFF7E2117),
    textPrimary: Color(0xFF20221F),
    textSecondary: Color(0xFF555951),
    textMuted: Color(0xFF666A62),
    danger: Color(0xFFB53425),
    dangerSoft: Color(0xFFFBEAE8),
    dangerStroke: Color(0xFFF3C6C0),
    stroke: Color(0xFFD2D5CD),
    divider: Color(0xFFE1E3DC),
    tabbarBg: Color(0xFFFBFBF8),
    onAccent: Color(0xFFFFFFFF),
    onAccent2: Color(0xFFF0D8D3),
    glow: Color(0x00000000),
    accentSoft: Color(0x14A92D20),
    accentStroke: Color(0x4DA92D20),
    accentArea: Color(0x0FA92D20),
    mapA: Color(0xFFF2F3EC),
    mapB: Color(0xFFE6E8E0),
    mapLine: Color(0xFFD9DCD4),
    chipBg: Color(0xFFFBFBF8),
    heroA: Color(0xFFFBFBF8),
    heroB: Color(0xFFFBFBF8),
    heroC: Color(0xFFFBFBF8),
    heroChip: Color(0x00000000),
    calMid: Color(0xFFCD7A6C),
    calLow: Color(0xFFEDDCD8),
    indicator: Color(0xFFD2D5CD),
    progressTrack: Color(0xFFD2D5CD),
    cardShadow: Color(0x00000000),
    inverseSurface: Color(0xFF20221F),
    onInverse: Color(0xFFFBFBF8),
    onInverseAccent: Color(0xFFF0937F),
    barColor: Color(0xFF20221F),
    ringA: Color(0xFFA92D20),
    ringB: Color(0xFF8A8878),
    radius: 4,
    chipRadius: 2,
    barRadius: 1,
    cardLook: CardLook.hairline,
    navLook: NavLook.text,
    buttonLook: ButtonLook.ink,
    rowLeading: RowLeading.date,
    onAccentSolid: Color(0xFFFFFFFF),
    highlight: Color(0xFFA92D20),
    onHighlight: Color(0xFFFFFFFF),
    heroInk: Color(0xFF20221F),
    heroMuted: Color(0xFF555951),
    heroAccent: Color(0xFF20221F),
    heroChipInk: Color(0xFF20221F),
    heroChipBorder: Color(0xFFD2D5CD),
    heroBorder: Color(0xFFD2D5CD),
    heroRule: Color(0xFF20221F),
    heroStatLook: HeroStatLook.ruled,
    barMuted: 0.72,
    displaySize: 56,
    heroGlow: false,
    heroLabelSpacing: 0,
    segmentedOutline: true,
    todayStamp: true,
    bodyFont: 'Noto Sans SC',
    titleFont: 'Training Journal Kai',
    titleFontFallback: _cjk,
    numberFont: 'Barlow Condensed',
    numberFontFallback: _cjk,
    numberLetterSpacing: 0,
    displayFont: 'Playfair Display',
    displayFontFallback: _cjk,
    displayItalic: false,
    displayLetterSpacing: -2,
    kickerSize: 10,
    kickerSpacing: 1,
    kickerColor: Color(0xFFA92D20),
    startRadius: 4,
    startGradient: false,
    startGlow: false,
    startColor: Color(0xFF20221F),
    startInk: Color(0xFFFBFBF8),
  );
}

/// 快捷取色：context.colors 随 ThemeController 更新。
/// 树上没有 ThemeController 时按当前 Material 主题反查调色板。
extension PaletteX on BuildContext {
  /// Non-listening access for tap handlers and asynchronous callbacks.
  AppPalette get readColors {
    final controller = Provider.of<ThemeController?>(this, listen: false);
    return controller?.effectivePalette ??
        AppPalette.fromThemeData(Theme.of(this));
  }

  AppPalette get colors {
    if (Provider.of<ThemeController?>(this, listen: false) == null) {
      return AppPalette.fromThemeData(Theme.of(this));
    }
    return select<ThemeController, AppPalette>((tc) => tc.effectivePalette);
  }
}

LinearGradient accentGradient(AppPalette p) => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [p.accent, p.accent2],
);

/// 主按钮渐变两端各加深，保证白字对比（清透玻璃与高燃运动）。
LinearGradient buttonGradient(AppPalette p) => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color.lerp(p.accent, Colors.black, 0.25)!,
    Color.lerp(p.accent, Colors.black, 0.40)!,
  ],
);

LinearGradient heroGradient(AppPalette p) => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  // 只有清透玻璃是三色渐变（靛蓝 → 中间蓝紫 → 天蓝），其余退化为一色。
  colors: [p.heroA, p.heroB, p.heroC],
  stops: p.heroA == p.heroB ? const [0, 1, 1] : const [0, 0.52, 1],
);

/// 页面背景：清透玻璃为纵向微渐变，其余主题纯色（返回 null 不包渐变）。
LinearGradient? bgGradient(AppPalette p) => p.style == AppThemeStyle.light
    ? const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFEDEFF8), Color(0xFFE4E9F5)],
      )
    : null;

RadialGradient mapGradient(AppPalette p) =>
    RadialGradient(colors: [p.mapA, p.mapB]);

/// 卡片外观。
BoxDecoration cardDecoration(
  AppPalette p, {
  double? radius,
  Color? color,
  bool border = true,
}) {
  final look = p.cardLook;
  return BoxDecoration(
    color: color ?? p.surface,
    borderRadius: BorderRadius.circular(radius ?? p.radius),
    border: border && look == CardLook.hairline
        ? Border.all(color: p.stroke)
        : null,
    boxShadow: look == CardLook.shadow
        ? [
            BoxShadow(
              color: p.cardShadow,
              blurRadius: 24,
              offset: const Offset(0, 8),
              spreadRadius: -8,
            ),
          ]
        : null,
  );
}

/// 主卡外观：渐变或纯色、发丝边、光晕。
BoxDecoration heroDecoration(AppPalette p, {double? radius}) => BoxDecoration(
  color: p.heroA,
  gradient: heroGradient(p),
  borderRadius: BorderRadius.circular(radius ?? p.heroCorner),
  border: p.heroBorder == null ? null : Border.all(color: p.heroBorder!),
  boxShadow: p.heroGlow
      ? [
          BoxShadow(
            color: p.glow,
            blurRadius: 32,
            offset: const Offset(0, 14),
            spreadRadius: -6,
          ),
        ]
      : null,
);

/// 卡片外的小按钮底（记录体重等）：发丝线卡主题用透明底 + 发丝线。
Color chipSurface(AppPalette p) =>
    p.cardLook == CardLook.hairline ? Colors.transparent : p.surface2;

BorderSide? chipBorder(AppPalette p) =>
    p.cardLook == CardLook.flat ? null : BorderSide(color: p.stroke);

/// 分段控件容器（周/月/年、月份切换）。
Color controlSurface(AppPalette p) =>
    p.buttonLook == ButtonLook.ink || p.navLook == NavLook.underline
    ? Colors.transparent
    : p.surface;

BorderSide? controlBorder(AppPalette p) =>
    p.cardLook == CardLook.flat ? null : BorderSide(color: p.stroke);

/// 分段控件选中项的底色与前景。
(Color, Color) controlSelected(AppPalette p) => switch (p.buttonLook) {
  ButtonLook.ink => (p.inverseSurface, p.onInverse),
  _ when p.tintedSelection => (p.accentSoft, p.accent),
  _ => (p.accent, p.onAccentSolid),
};

// 每套主题的 ThemeData 只构建一次并复用。组件主题里有按状态取值的回调，
// 每次新建的 ThemeData 彼此不相等，MaterialApp 一重建就会触发一段主题过渡动画；
// 复用同一个实例可以避免这种无意义的全局重绘。
final _themeCache = <AppThemeStyle, ThemeData>{};

ThemeData buildTheme(AppThemeStyle style) =>
    _themeCache[style] ??= _buildTheme(style);

ThemeData _buildTheme(AppThemeStyle style) {
  final p = AppPalette.of(style);
  final base = ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
  );
  final primary = p.materialPrimary;
  final onPrimary = p.onMaterialPrimary;
  final fill = p.buttonFill;
  final onFill = p.onButtonFill;
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(p.radius),
  );
  final scheme = base.colorScheme.copyWith(
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: p.accentSoft,
    onPrimaryContainer: p.textPrimary,
    primaryFixed: fill,
    primaryFixedDim: p.accentDeep,
    onPrimaryFixed: onFill,
    onPrimaryFixedVariant: p.textPrimary,
    secondary: primary,
    onSecondary: onPrimary,
    secondaryContainer: p.surface2,
    onSecondaryContainer: p.textPrimary,
    secondaryFixed: fill,
    secondaryFixedDim: p.accentDeep,
    onSecondaryFixed: onFill,
    onSecondaryFixedVariant: p.textPrimary,
    tertiary: primary,
    onTertiary: onPrimary,
    tertiaryContainer: p.accentSoft,
    onTertiaryContainer: p.textPrimary,
    tertiaryFixed: fill,
    tertiaryFixedDim: p.accentDeep,
    onTertiaryFixed: onFill,
    onTertiaryFixedVariant: p.textPrimary,
    error: p.danger,
    onError: p.isDarkSurface ? p.bg : Colors.white,
    errorContainer: p.dangerSoft,
    onErrorContainer: p.danger,
    surface: p.surface,
    onSurface: p.textPrimary,
    surfaceDim: p.surface2,
    surfaceBright: p.surface,
    surfaceContainerLowest: p.bg,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface2,
    surfaceContainerHigh: p.surface2,
    surfaceContainerHighest: p.surface2,
    onSurfaceVariant: p.textSecondary,
    outline: p.stroke,
    outlineVariant: p.divider,
    shadow: p.cardShadow,
    scrim: Colors.black54,
    inverseSurface: p.inverseSurface,
    onInverseSurface: p.onInverse,
    inversePrimary: p.onInverseAccent,
    surfaceTint: Colors.transparent,
  );
  final input = InputDecorationTheme(
    filled: true,
    fillColor: p.surface2,
    labelStyle: appTextStyle(p, color: p.textSecondary),
    hintStyle: appTextStyle(p, color: p.textMuted),
    helperStyle: appTextStyle(p, color: p.textSecondary, fontSize: 12),
    errorStyle: appTextStyle(p, color: p.danger, fontSize: 12),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: _inputBorder(p, p.stroke),
    enabledBorder: _inputBorder(p, p.stroke),
    focusedBorder: _inputBorder(p, p.actionForeground, width: 2),
    errorBorder: _inputBorder(p, p.danger),
    focusedErrorBorder: _inputBorder(p, p.danger, width: 2),
  );
  return base.copyWith(
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.surface,
    cardColor: p.surface,
    dividerColor: p.divider,
    focusColor: p.accentSoft,
    hoverColor: p.accentSoft,
    highlightColor: p.accentSoft,
    splashColor: p.accentSoft,
    disabledColor: p.textMuted,
    splashFactory: InkSparkle.splashFactory,
    colorScheme: scheme,
    textTheme: base.textTheme.apply(
      bodyColor: p.textPrimary,
      displayColor: p.textPrimary,
      fontFamily: p.bodyFont,
      fontFamilyFallback: p.bodyFont == null ? null : const ['Noto Sans SC'],
    ),
    iconTheme: IconThemeData(color: p.textSecondary),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: p.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      // 没有自带标题样式的页面（体重记录、AI 服务设置等）标题也跟随主题字体。
      titleTextStyle: titleStyle(p, size: 18, weight: FontWeight.w600),
    ),
    inputDecorationTheme: input,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: primary,
      selectionColor: p.accentSoft,
      selectionHandleColor: primary,
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      inputDecorationTheme: input,
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      textStyle: appTextStyle(p),
    ),
    // 对话框主题两端类名冲突（3.22=DialogTheme，3.47=DialogThemeData 且
    // 互不兼容赋值），无法共用，暂以默认对话框样式换取双工具链可编译。
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: AppLayout.contentWidth),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: p.surface2,
      headerForegroundColor: p.textPrimary,
      todayForegroundColor: WidgetStatePropertyAll(primary),
      todayBorder: BorderSide(color: primary),
      rangeSelectionBackgroundColor: p.accentSoft,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.surface2,
      selectedColor: p.accentSoft,
      checkmarkColor: primary,
      side: BorderSide(color: p.stroke),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(p.chipRadius),
      ),
      labelStyle: appTextStyle(p, fontSize: 13),
      secondaryLabelStyle: appTextStyle(p, fontSize: 13),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? onPrimary : p.textSecondary,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? primary : p.surface2,
      ),
      trackOutlineColor: WidgetStatePropertyAll(p.stroke),
    ),
    checkboxTheme: CheckboxThemeData(
      checkColor: WidgetStatePropertyAll(onPrimary),
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? primary
            : Colors.transparent,
      ),
      side: BorderSide(color: p.textMuted),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(p.chipRadius),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: onFill,
        minimumSize: const Size(48, 52),
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: onFill,
        surfaceTintColor: Colors.transparent,
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.actionForeground,
        side: BorderSide(color: p.stroke),
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.actionForeground,
        shape: shape,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: p.progressTrack,
      circularTrackColor: p.progressTrack,
    ),
  );
}

OutlineInputBorder _inputBorder(AppPalette p, Color color, {double width = 1}) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(p.chipRadius),
      borderSide: BorderSide(color: color, width: width),
    );

// ---------------------------------------------------------------------------
// 字体辅助：每套主题有自己的正文、标题、数字、展示数字与眉题。
// ---------------------------------------------------------------------------

/// 颜色是否可见。主题里「不投影、不发光」统一记作全透明。
/// 兼容 ohos-flutter 3.22：不使用 a / alpha / toARGB32。
bool isVisible(Color c) => c != const Color(0x00000000);

/// 按 0..1 透明度派生颜色（兼容 ohos-flutter 3.22，不用 withValues）。
Color scaleAlpha(Color c, double a) => c.withAlpha((a * 255).round());

/// 正文。
TextStyle appTextStyle(
  AppPalette p, {
  double fontSize = 14,
  FontWeight fontWeight = FontWeight.normal,
  Color? color,
  double letterSpacing = 0,
  double? height,
}) {
  return TextStyle(
    fontFamily: p.bodyFont,
    fontFamilyFallback: p.bodyFont == null ? null : const ['Noto Sans SC'],
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color ?? p.textPrimary,
    letterSpacing: letterSpacing,
    height: height,
  );
}

/// 区块标题。训练手账用楷体，靠字形与正文区分。
TextStyle sectionStyle(
  AppPalette p, {
  double size = 15,
  Color? color,
  FontWeight weight = FontWeight.w700,
}) => p.titleFont == 'Training Journal Kai'
    ? TextStyle(
        fontFamily: p.titleFont,
        fontFamilyFallback: p.titleFontFallback,
        fontSize: size + 2,
        fontWeight: FontWeight.w400,
        color: color ?? p.textPrimary,
        height: 1.3,
      )
    : appTextStyle(
        p,
        fontSize: size,
        fontWeight: weight,
        color: color ?? p.textPrimary,
      );

/// 页面标题：编辑风用衬线体，训练手账用楷体。
/// 中文一律有随包回退：AppBar 标题不经过页面的 DefaultTextStyle，
/// 没有回退时中文字形会落到引擎内置字体上。
TextStyle titleStyle(
  AppPalette p, {
  double size = 26,
  Color? color,
  FontWeight weight = FontWeight.bold,
}) => TextStyle(
  fontFamily: p.titleFont,
  fontFamilyFallback: const ['Noto Sans SC'],
  fontSize: size,
  // 楷体只随包提供常规字重，标题靠字号建立层级，不做伪粗体。
  fontWeight: p.titleFont == 'Training Journal Kai' ? FontWeight.w400 : weight,
  color: color ?? p.textPrimary,
  height: 1.2,
);

/// 行内数字（列表里的里程、时间、配速）。
TextStyle numberStyle(
  AppPalette p, {
  double size = 16,
  Color? color,
  FontWeight weight = FontWeight.bold,
}) => TextStyle(
  fontFamily: p.numberFont,
  fontFamilyFallback: p.numberFontFallback,
  fontSize: size,
  fontWeight: weight,
  letterSpacing: p.numberLetterSpacing,
  color: color ?? p.textPrimary,
  height: 1.1,
);

/// 展示用大数字：夜间为粗斜体紧凑数字，编辑风与训练手账为衬线体。
TextStyle displayNumberStyle(
  AppPalette p, {
  double size = 48,
  Color? color,
  FontWeight weight = FontWeight.bold,
}) {
  return TextStyle(
    fontFamily: p.displayFont,
    fontFamilyFallback: p.displayFontFallback,
    fontStyle: p.displayItalic ? FontStyle.italic : FontStyle.normal,
    fontSize: size,
    fontWeight: weight,
    letterSpacing: p.displayLetterSpacing,
    height: 1,
    color: color ?? p.textPrimary,
  );
}

/// 英文眉题（如 "RUN" / "STATS"）：编辑风为宽字距 Inter，起跑读数为紧凑大写。
/// 只有用眉题的主题（[AppPalette.hasKicker]）才显示它。
TextStyle kickerStyle(AppPalette p, {Color? color, double? size}) {
  return TextStyle(
    fontFamily: p.kickerFont ?? 'Inter',
    fontFamilyFallback: const ['Noto Sans SC'],
    fontSize: size ?? p.kickerSize,
    fontWeight: FontWeight.w700,
    letterSpacing: p.kickerSpacing,
    color: color ?? p.kickerColor,
  );
}

// —— 主卡上的文字 ——

/// 主卡的色调。[quiet] 是次一级的主卡（如统计页的本周里程）：强调色在纸面上
/// 不够清楚的主题（编辑风）把它留在纸面上，只用强调色画进度与标记；
/// 其余主题的 quiet 主卡与主位主卡相同。
class HeroTone {
  const HeroTone(this.c, {this.quiet = false});

  final AppPalette c;
  final bool quiet;

  static HeroTone of(BuildContext context, {bool quiet = false}) =>
      HeroTone(context.colors, quiet: quiet);

  bool get paper => quiet && !c.accentOnPaper;

  /// 文字、数字与次要文字。
  Color get ink => paper ? c.textPrimary : c.heroInk;
  Color get number => paper ? c.textPrimary : c.heroAccent;
  Color get muted => paper ? c.textSecondary : c.heroMuted;

  /// 色块及其边线。
  Color get chip => paper ? Colors.transparent : c.heroChip;
  Color? get chipBorder => paper ? c.stroke : c.heroChipBorder;

  /// 进度条。
  Color get bar => paper ? c.accent : (c.heroBarColor ?? c.accent);

  Color get track =>
      paper ? c.progressTrack : (c.heroTrack ?? c.progressTrack);

  /// 卡片外观：纸面主卡沿用普通卡片的发丝线外观。
  Decoration decoration({double? radius}) => paper
      ? cardDecoration(c, radius: radius)
      : heroDecoration(c, radius: radius);

  TextStyle labelText({double size = 12}) => paper
      ? TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: const ['Noto Sans SC'],
          fontSize: size,
          fontWeight: FontWeight.w700,
          letterSpacing: 2,
          color: muted,
        )
      : heroLabelStyle(c, size: size);

  TextStyle numberText({double? size, FontWeight weight = FontWeight.bold}) =>
      displayNumberStyle(
        c,
        size: size ?? c.displaySize,
        color: number,
        weight: weight,
      );

  TextStyle valueText({
    double size = 15,
    Color? color,
    FontWeight weight = FontWeight.bold,
  }) => numberStyle(c, size: size, color: color ?? ink, weight: weight);

  TextStyle mutedText({double size = 12}) =>
      appTextStyle(c, fontSize: size, color: muted);
}

/// 主卡标签（如「本周里程」）。夜间拉开字距，是它的标识之一。
TextStyle heroLabelStyle(AppPalette p, {double size = 12, Color? color}) =>
    appTextStyle(
      p,
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: color ?? p.heroMuted,
      letterSpacing: p.heroLabelSpacing,
    );

/// 主卡大数字。
TextStyle heroNumberStyle(
  AppPalette p, {
  double? size,
  Color? color,
  FontWeight weight = FontWeight.bold,
}) => displayNumberStyle(
  p,
  size: size ?? p.displaySize,
  color: color ?? p.heroAccent,
  weight: weight,
);

/// 主卡上的单位与次要文字。
TextStyle heroMutedStyle(AppPalette p, {double size = 12, Color? color}) =>
    appTextStyle(p, fontSize: size, color: color ?? p.heroMuted);

/// 主卡指标块里的数值。
TextStyle heroValueStyle(
  AppPalette p, {
  double size = 15,
  Color? color,
  FontWeight weight = FontWeight.bold,
}) => numberStyle(p, size: size, color: color ?? p.heroInk, weight: weight);

/// 时长 → "1:42:30" / "28:32"
String formatDuration(Duration d) {
  final h = d.inHours,
      m = d.inMinutes.remainder(60),
      s = d.inSeconds.remainder(60);
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// 配速（秒/公里）→ 5'29" 样式
String formatPace(double? secPerKm) {
  if (secPerKm == null ||
      !secPerKm.isFinite ||
      secPerKm <= 0 ||
      secPerKm > 3600) {
    return "--'--\"";
  }
  // 先整体取整再拆分，避免秒位 59.5+ 四舍五入成 60 显示 "5'60""。
  final total = secPerKm.round();
  final m = total ~/ 60, s = total % 60;
  return "$m'${s.toString().padLeft(2, '0')}\"";
}

String formatSpeedKmh(double? kmh) =>
    kmh == null || !kmh.isFinite ? '—' : '${kmh.toStringAsFixed(1)} km/h';
