import 'package:flutter/material.dart';

import '../widgets/app_toast.dart';

import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/prefs.dart';
import '../core/calendar.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../models/run_record.dart';
import '../services/app_data.dart';
import '../services/run_draft.dart';
import '../services/run_storage.dart';
import '../widgets/load_error_page.dart';
import '../widgets/common.dart';
import '../widgets/pacing_goal_card.dart';
import 'body_weight_page.dart';
import 'detail_page.dart';
import 'marathon_training_page.dart';
import 'manual_entry_page.dart';

class HomePage extends StatefulWidget {
  final VoidCallback? onSeeAllTap;

  const HomePage({super.key, this.onSeeAllTap});

  @override
  HomePageState createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  (double, int, int, int)? _week;
  List<double>? _weekKm;
  List<RunRecord>? _recent;
  double _weeklyGoal = 20;
  RunDraft? _draft;
  bool _draftBusy = false;
  bool _loadError = false;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    load();
    AppData.instance.addListener(_onDataChanged);
  }

  @override
  void dispose() {
    AppData.instance.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() => load();

  /// 安全进度：目标非法（0/负）或结果非有限值时返回 0，避免 NaN 传入环/进度条。
  double _safeRatio(double v, double goal) {
    if (goal <= 0 || !goal.isFinite || !v.isFinite) return 0;
    return (v / goal).clamp(0.0, 1.0);
  }

  Future<void> load() async {
    final version = ++_loadVersion;
    setState(() => _loadError = false);
    try {
      final db = RunDatabase.instance;
      // 并行查询，缩短首屏数据等待。
      final results = await Future.wait([
        Prefs.instance.load(),
        db.weekSummary(),
        db.weeklyKm(),
        db.listRuns(limit: 3),
        RunDraft.load(),
      ]);
      final draft = results[4] as RunDraft?;
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _week = results[1] as (double, int, int, int);
        _weekKm = results[2] as List<double>;
        _recent = results[3] as List<RunRecord>;
        _weeklyGoal = Prefs.instance.weeklyGoalKm;
        _draft = draft != null && draft.recoverable ? draft : null;
      });
    } catch (_) {
      if (mounted && version == _loadVersion) setState(() => _loadError = true);
    }
  }

  Future<void> _saveDraft() async {
    final draft = _draft;
    if (draft == null || _draftBusy) return;
    setState(() => _draftBusy = true);
    try {
      await RunStorage.save(draft.record, draft.points);
    } catch (_) {
      if (!mounted) return;
      showAppToast(context, '保存失败，请重试'.tr);
    } finally {
      if (mounted) setState(() => _draftBusy = false);
    }
  }

  Future<void> _discardDraft() async {
    final draft = _draft;
    if (draft == null || _draftBusy) return;
    setState(() => _draftBusy = true);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('放弃未完成的记录？'.tr),
          content: Text('这条轨迹数据将被删除，无法恢复。'.tr),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消'.tr),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('放弃'.tr),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await RunStorage.discard(draft.sessionKey);
    } catch (_) {
      if (mounted) {
        showAppToast(context, '放弃失败，请重试'.tr);
      }
    } finally {
      if (mounted) setState(() => _draftBusy = false);
    }
  }

  Future<void> _openManualEntry() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ManualEntryPage()));
  }

  Future<void> _openBodyWeight() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const BodyWeightPage(openToday: true)),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LocaleController>();
    if (_loadError) return LoadErrorPage(onRetry: load);
    final c = context.colors;
    final week = _week;
    return Scaffold(
      body: Backdrop(
        child: SafeArea(
          // 顶部避让随列表一起滚动，避免状态栏下方出现固定裁切边缘。
          top: false,
          bottom: false,
          child: ListView(
            // 底部留出悬浮标签栏高度，阻尼回弹滚动。
            physics: dampedPhysics,
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.of(context).padding.top + 8,
              20,
              tabScrollBottomPadding(context),
            ),
            children: [
              _header(c),
              const SizedBox(height: 8),
              if (_draft != null) ...[
                _draftCard(c),
                const SizedBox(height: 16),
              ],
              if (week != null)
                _heroCard(c, week.$1, week.$2, week.$3, week.$4),
              const SizedBox(height: 12),
              const PacingGoalCard(),
              const SizedBox(height: 12),
              _trainingPlanCard(c),
              const SizedBox(height: 12),
              _manualEntryCard(c),
              const SizedBox(height: 12),
              if (_weekKm != null) _weekChart(c, _weekKm!),
              const SizedBox(height: 16),
              _recentSection(c),
            ],
          ),
        ),
      ),
    );
  }

  Widget _trainingPlanCard(AppPalette c) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const MarathonTrainingPage())),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.calendar_month_outlined, color: c.actionForeground),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '马拉松训练计划 · 我的赛事'.tr,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '查看每日训练、配速和完成情况'.tr,
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  /// 手动补录入口（跑步机、忘带手机等无轨迹场景）。
  Widget _manualEntryCard(AppPalette c) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: _openManualEntry,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.edit_note_rounded,
                  size: 18,
                  color: c.actionForeground,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '手动补录'.tr,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(AppPalette c) {
    final hour = DateTime.now().hour;
    final greet = hour < 11
        ? '早上好'.tr
        : hour < 14
        ? '中午好'.tr
        : hour < 19
        ? '下午好'.tr
        : '晚上好'.tr;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Kicker('RUN'),
              Text(
                '$greet${'，'.tr}${'跑者'.tr}',
                style: TextStyle(fontSize: 13, color: c.textSecondary),
              ),
              const SizedBox(height: 2),
              const AppTitle('跑迹 RunTrail'),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // 右上角入口：记录体重（替代原"我的"头像，进入体重记录页并弹出今日录入）。
        Semantics(
          button: true,
          child: InkWell(
            onTap: _openBodyWeight,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: chipSurface(c),
                borderRadius: BorderRadius.circular(c.chipRadius),
                border: chipBorder(c) == null
                    ? null
                    : Border.all(color: chipBorder(c)!.color),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.monitor_weight_outlined,
                    size: 18,
                    color: c.actionForeground,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '记录体重'.tr,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _heroCard(
    AppPalette c,
    double km,
    int seconds,
    int count,
    int calories,
  ) {
    final ratio = _safeRatio(km, _weeklyGoal);
    final unit = c.displaySize >= 64 ? 22.0 : 17.0;
    // 本周里程是统计页里次一级的主卡：编辑风把它留在纸面上。
    const quiet = true;
    final tone = HeroTone(c, quiet: quiet);
    return HeroCard(
      quiet: quiet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              HeroLabel('本周里程'.tr, quiet: quiet),
              HeroChip(
                quiet: quiet,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.gps_fixed, size: 12, color: tone.muted),
                    const SizedBox(width: 5),
                    Text(
                      '${'目标'.tr} ${Prefs.formatGoal(_weeklyGoal)} km',
                      style: tone.mutedText(size: 10),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(km.toStringAsFixed(1), style: tone.numberText()),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'km',
                    style: tone.valueText(
                      size: unit,
                      color: tone.ink,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 进度：进度条或刻度尺；指标：环形或色块，由主题决定。
          HeroProgressView(value: ratio, max: _weeklyGoal, quiet: quiet),
          HeroStats(
            quiet: quiet,
            items: c.heroStatLook == HeroStatLook.rings
                ? [
                    HeroStatItem('周目标'.tr, '${(ratio * 100).round()}%', progress: ratio),
                    // 时长环以一小时为满环。
                    HeroStatItem(
                      '时长'.tr,
                      formatDuration(Duration(seconds: seconds)),
                      progress: _safeRatio(seconds.toDouble(), 3600),
                    ),
                    // 卡路里目标跟随周目标（每公里约 67 kcal）。
                    HeroStatItem(
                      '千卡'.tr,
                      '$calories',
                      progress: _safeRatio(calories.toDouble(), _weeklyGoal * 67),
                    ),
                  ]
                : [
                    HeroStatItem(
                      '时长'.tr,
                      formatDuration(Duration(seconds: seconds)),
                      icon: Icons.timer_outlined,
                    ),
                    HeroStatItem('次数'.tr, '$count ${'次'.tr}', icon: Icons.directions_run),
                    HeroStatItem('消耗'.tr, '$calories kcal', icon: Icons.local_fire_department_outlined),
                  ],
          ),
        ],
      ),
    );
  }

  /// 上次跑步未正常结束（进程被杀）时显示的恢复卡。
  Widget _draftCard(AppPalette c) {
    final draft = _draft!;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c.accentSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.restore_rounded,
              size: 18,
              color: c.actionForeground,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '有一次未保存的跑步'.tr,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${(draft.distanceM / 1000).toStringAsFixed(2)} km · '
                  '${formatDuration(Duration(milliseconds: draft.elapsedMs))}',
                  style: TextStyle(fontSize: 11, color: c.textSecondary),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _draftBusy ? null : _discardDraft,
            child: Text(
              '放弃'.tr,
              style: TextStyle(fontSize: 12, color: c.danger),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.accent,
              foregroundColor: c.onAccentSolid,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: _draftBusy ? null : _saveDraft,
            child: Text('保存'.tr, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _weekChart(AppPalette c, List<double> km) {
    return AppCard(
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text('本周活动'.tr, style: sectionStyle(c)),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: c.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '公里'.tr,
                    style: TextStyle(fontSize: 11, color: c.textSecondary),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          WeekBars(km: km, todayIndex: DateTime.now().weekday - 1),
        ],
      ),
    );
  }

  Widget _recentSection(AppPalette c) {
    final runs = _recent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text('最近跑步'.tr, style: sectionStyle(c)),
            TextButton(
              onPressed: widget.onSeeAllTap,
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '全部'.tr,
                    style: TextStyle(fontSize: 12, color: c.textSecondary),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: c.textMuted,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (runs == null)
          Center(
            child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
          )
        else if (runs.isEmpty)
          AppCard(
            child: Center(
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  Icon(Icons.directions_run, size: 36, color: c.textMuted),
                  const SizedBox(height: 10),
                  Text(
                    '还没有跑步记录\n点击下方按钮开始第一次跑步吧'.tr,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: c.textSecondary,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            radius: AppRadius.md,
            child: Column(
              children: [
                for (final (i, r) in runs.indexed) ...[
                  if (i > 0) Divider(height: 1, color: c.divider),
                  _runRow(c, r),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _runRow(AppPalette c, RunRecord r) {
    final title = r.displayTitle;
    final today = Calendar.daysBetween(
      Calendar.day(DateTime.now()),
      Calendar.day(r.start),
    ) == 0;
    return InkWell(
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => DetailPage(record: r))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ListLeading(
              icon: r.isManual ? Icons.edit_note_rounded : _dayIcon(r.start),
              date: r.start,
              today: today,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.isEmpty ? formatRunTime(r.start) : title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: c.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${'配速'.tr} ${formatPace(r.avgPaceSecPerKm)}  ·  ${formatDuration(Duration(seconds: r.durationS))}',
                    style: TextStyle(fontSize: 11, color: c.textSecondary),
                  ),
                ],
              ),
            ),
            Text(
              '${r.distanceKm.toStringAsFixed(2)} km',
              style: numberStyle(c, size: 14),
            ),
          ],
        ),
      ),
    );
  }
}

IconData _dayIcon(DateTime t) {
  final h = t.hour;
  if (h >= 5 && h < 8) return Icons.wb_twilight;
  if (h >= 8 && h < 17) return Icons.wb_sunny_outlined;
  if (h >= 17 && h < 20) return Icons.nights_stay_outlined;
  return Icons.dark_mode_outlined;
}

String formatRunTime(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = Calendar.daysBetween(today, day);
  final hh =
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  if (diff == 0) return '${'今天'.tr} $hh';
  if (diff == 1) return '${'昨天'.tr} $hh';
  if (LocaleController.instance.isEnglish) {
    final year = t.year == now.year ? '' : ', ${t.year}';
    return '${enMonthAbbr[t.month - 1]} ${t.day}$year, $hh';
  }
  final year = t.year == now.year ? '' : '${t.year}年';
  return '$year${t.month}月${t.day}日 $hh';
}
