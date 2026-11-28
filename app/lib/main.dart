import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import 'core/i18n.dart';
import 'core/prefs.dart';
import 'core/theme.dart';
import 'core/theme_controller.dart';
import 'core/launcher_icon_controller.dart';
import 'pages/countdown_page.dart';
import 'pages/course_page.dart';
import 'pages/courses_page.dart';
import 'pages/history_page.dart';
import 'pages/home_page.dart';
import 'pages/profile_page.dart';
import 'pages/running_page.dart';
import 'pages/stats_page.dart';
import 'services/run_tracker.dart';
import 'services/run_draft.dart';
import 'services/live_pacing_coach.dart';
import 'services/app_data.dart';
import 'services/courses.dart';
import 'services/diagnostics.dart';
import 'services/tts_service.dart';
import 'widgets/splash_gate.dart';
import 'widgets/app_toast.dart';
import 'widgets/app_nav_bar.dart';
import 'widgets/badges_card.dart';
import 'widgets/run_start_confirmation.dart';

Future<void> main() async {
  await runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      // 未捕获异常本地落盘（我的 → 诊断日志可查看），无网络上报。
      Diagnostics.install();
      unawaited(Diagnostics.logStartup());
      final themeController = ThemeController();
      final localeController = LocaleController.instance;
      // 在首帧前恢复保存的主题和语言；过场与首页共用同一调色板。
      // 偏好通道异常或无响应也必须继续启动，不能无限停在原生启动页。
      await Future.wait([
        themeController.load(),
        localeController.load().timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        ),
      ]);
      runApp(RunTrailApp(themeController: themeController, showSplash: true));
    },
    (error, stack) {
      // runZonedGuarded 兜底：Diagnostics.install 已接管 PlatformDispatcher，
      // 这里主要防御安装前的同步异常。
      unawaited(Diagnostics.logError('ZONE', error, stack));
    },
  );
}

class RunTrailApp extends StatelessWidget {
  final ThemeController themeController;

  /// 正常冷启动播放一次；组件/页面测试和嵌入场景默认不播放。
  final bool showSplash;

  const RunTrailApp({
    super.key,
    required this.themeController,
    this.showSplash = false,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => RunTracker()),
        ChangeNotifierProvider.value(value: themeController),
        ChangeNotifierProvider(
          lazy: false,
          create: (_) => LauncherIconController(themeController)..load(),
        ),
        ChangeNotifierProvider.value(value: LocaleController.instance),
      ],
      child: Builder(
        builder: (context) {
          final tc = context.watch<ThemeController>();
          // 沉浸式状态栏：内容延伸至系统栏下方，状态栏/导航栏透明。
          // 只在明暗变化时设置一次，避免每次 build 重复调用系统通道。
          // 浅色底主题（清透玻璃、编辑风、周节奏、训练手账）用深色图标，深色底主题反之。
          final darkIcons = !tc.effectivePalette.isDarkSurface;
          _syncSystemUi(darkIcons);
          final overlayStyle = SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: darkIcons
                ? Brightness.dark
                : Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: darkIcons
                ? Brightness.dark
                : Brightness.light,
            systemNavigationBarDividerColor: Colors.transparent,
            systemStatusBarContrastEnforced: false,
            systemNavigationBarContrastEnforced: false,
          );
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: ListenableBuilder(
              listenable: LocaleController.instance,
              builder: (context, _) => MaterialApp(
                title: '跑迹 RunTrail'.tr,
                debugShowCheckedModeBanner: false,
                // ThemeController 已解析 auto/时间逻辑，直接给出目标风格。
                theme: buildTheme(tc.effectiveStyle),
                // 启动动画跟随已保存主题；首页同时预热且不因过场移除重建。
                home: SplashGate(enabled: showSplash, child: const HomeShell()),
              ),
            ),
          );
        },
      ),
    );
  }

  static bool? _lastDarkIcons;

  void _syncSystemUi(bool darkIcons) {
    if (_lastDarkIcons == darkIcons) return;
    _lastDarkIcons = darkIcons;
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: darkIcons ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: darkIcons
            ? Brightness.dark
            : Brightness.light,
        systemNavigationBarDividerColor: Colors.transparent,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarContrastEnforced: false,
      ),
    );
  }
}

/// 首页、课程、统计、我的和中央开跑入口。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  bool _starting = false;
  Timer? _dateTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 训练页曾单独保存外观。合并为六套全局主题后提示一次去哪里选回。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tc = context.read<ThemeController>();
      final legacy = tc.legacyNotice;
      if (legacy == null || !mounted) return;
      tc.clearLegacyNotice();
      showAppToast(
        context,
        '${'训练页原用的「'.tr}$legacy${'」外观已并入外观主题，可在“我的 → 外观主题”选回'.tr}',
      );
    });
    _dateTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      AppData.instance.refreshForDate();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!AppData.instance.refreshForDate()) AppData.instance.bump();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dateTimer?.cancel();
    super.dispose();
  }

  late final _pages = [
    // 首页与统计内容对调：启动即见数据统计；原首页内容移至"统计"tab。
    const StatsPage(),
    const CoursesPage(),
    HomePage(
      // 历史 tab 已让位给课程；全部记录从列表页"全部"以路由进入。
      onSeeAllTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const HistoryPage())),
    ),
    const ProfilePage(),
  ];

  Future<void> _startRun() async {
    if (_starting) return;
    setState(() => _starting = true);
    final tracker = context.read<RunTracker>();
    try {
      final draft = await RunDraft.load();
      if (!mounted) return;
      if (draft != null && draft.recoverable) {
        // 未完成记录卡在"统计"tab 的记录列表页（与首页内容对调后）。
        setState(() => _index = 2);
        AppData.instance.bump();
        showAppToast(context, '请先保存或放弃统计页的未完成记录，再开始新跑步'.tr);
        return;
      }
      if (!await tracker.ensurePermission()) {
        final deniedForever =
            await Geolocator.checkPermission() ==
            LocationPermission.deniedForever;
        if (!mounted) return;
        if (deniedForever) {
          // 永久拒绝：系统弹窗不再出现，引导去设置页手动开启。
          final go = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('需要定位权限'.tr),
              content: Text('记录跑步轨迹需要定位权限，请在系统设置中允许"使用期间"访问位置。'.tr),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('取消'.tr),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text('去设置'.tr),
                ),
              ],
            ),
          );
          if (go == true) unawaited(Geolocator.openAppSettings());
          return;
        }
        showAppToast(context, '需要定位权限才能记录跑步轨迹'.tr);
        return;
      }
      if (!await tracker.isServiceEnabled()) {
        if (!mounted) return;
        showAppToast(context, '定位服务未开启，请在系统设置中打开定位'.tr);
        return;
      }
      if (!mounted) return;
      // 首次提示热身，明确选择后持久保存；取消不算已提醒。
      if (Prefs.instance.voiceEnabled) {
        unawaited(TtsService.ensureInitialized());
      }
      final choice = await showRunStartConfirmation(context);
      if (!mounted) return;
      if (choice == RunStartChoice.warmup) {
        // 中途放弃热身视为取消本次开跑；完成热身进入倒计时。
        final done = await Navigator.of(context)
            .push<bool>(CoursePage.route(warmupCourse, '热身完成！'));
        if (done != true || !mounted) return;
      } else if (choice != RunStartChoice.run) {
        // 对话框被系统返回关闭：不开始跑步。
        return;
      }
      final ready = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) =>
              CountdownPage(onComplete: () => Navigator.of(context).pop(true)),
        ),
      );
      if (ready != true || !mounted) return;
      final pacingGoal = await PacingGoalStore.instance.resolveActiveGoal();
      if (!mounted) return;
      // start 可能因权限/服务在倒计时期间变化而失败，失败则不进入跑步页。
      final started = await tracker.start(goal: pacingGoal);
      if (!started || !mounted) {
        if (mounted) {
          showAppToast(context, '无法开始跑步：定位不可用'.tr);
        }
        return;
      }
      await Navigator.of(context).push(RunningPage.route());
    } catch (_) {
      if (mounted) {
        showAppToast(context, '无法开始跑步，请检查定位与存储后重试'.tr);
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // home 是 const 实例，MaterialApp 重建会被 Element 短路；
    // 必须显式 watch 才能在语言切换时重建底栏。
    context.watch<LocaleController>();
    final c = context.colors;
    return Scaffold(
      // 内容延伸到底部悬浮栏下方，实现透明悬浮效果。
      extendBody: true,
      body: BadgeUnlockListener(
        active: _index == 0 || _index == 2,
        child: _LazyIndexedStack(index: _index, children: _pages),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: AppNavBar(
          items: [
            NavItem.icon(Icons.cottage_outlined, '首页'.tr),
            NavItem.icon(Icons.play_circle_outline, '课程'.tr),
            NavItem.icon(Icons.bar_chart_rounded, '统计'.tr),
            NavItem.icon(Icons.person_outline, '我的'.tr),
          ],
          index: _index,
          onSelected: (index) {
            AppData.instance.refreshForDate();
            setState(() => _index = index);
          },
          center: _startButton(c),
        ),
      ),
    );
  }

  Widget _startButton(AppPalette c) {
    final full = c.navLook != NavLook.glass && c.navLook != NavLook.ink;
    final label = (_starting ? '正在准备跑步' : '开始跑步').tr;
    return Semantics(
      label: label,
      button: true,
      enabled: !_starting,
      child: GestureDetector(
        onTap: _starting ? null : _startRun,
        child: Container(
          // 悬浮胶囊里是渐变或实心圆钮；通栏条里是主题色的圆角方钮。
          width: full ? 54 : 58,
          height: full ? 54 : 58,
          decoration: BoxDecoration(
            gradient: c.startGradient ? accentGradient(c) : null,
            color: c.startGradient ? null : c.startColor,
            shape: full ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: full ? BorderRadius.circular(c.startRadius) : null,
            boxShadow: c.startGlow
                ? [
                    BoxShadow(
                      color: c.glow,
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: _starting
                ? SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: c.startInk,
                    ),
                  )
                : Icon(
                    Icons.play_arrow_rounded,
                    size: full ? 26 : 30,
                    color: c.startInk,
                  ),
          ),
        ),
      ),
    );
  }
}

// 懒加载 IndexedStack：首次切到的 tab 才构建，之后保持存活（保留滚动位置与状态）。
/// 避免 4 个页面在启动时全部 build + 全部查数据库，拖慢首帧。
class _LazyIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;

  const _LazyIndexedStack({required this.index, required this.children});

  @override
  State<_LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<_LazyIndexedStack>
    with SingleTickerProviderStateMixin {
  final Set<int> _visited = {0};
  late final AnimationController _arrival = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  );
  late final Animation<double> _ease = _arrival.drive(
    CurveTween(curve: Curves.easeOutCubic),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) _arrival.value = 1;
  }

  @override
  void didUpdateWidget(_LazyIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    if (MediaQuery.of(context).disableAnimations) {
      _arrival.value = 1;
    } else {
      _arrival.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _arrival.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    final pages = IndexedStack(
      index: widget.index,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _visited.contains(i)
              ? TickerMode(
                  enabled: i == widget.index,
                  child: ExcludeFocus(
                    excluding: i != widget.index,
                    child: widget.children[i],
                  ),
                )
              : const SizedBox.shrink(),
      ],
    );
    return FadeTransition(
      opacity: _ease.drive(Tween(begin: 0.82, end: 1.0)),
      child: SlideTransition(
        position: _ease.drive(
          Tween(begin: const Offset(0, 0.012), end: Offset.zero),
        ),
        child: pages,
      ),
    );
  }
}
