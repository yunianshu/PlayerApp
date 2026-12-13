import 'package:flutter/material.dart';

import '../widgets/app_toast.dart';

import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/prefs.dart';
import '../core/calendar.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';
import '../data/database.dart';
import '../models/run_record.dart';
import '../services/app_data.dart';
import '../services/run_draft.dart';
import '../services/run_storage.dart';
import '../widgets/load_error_page.dart';
import '../widgets/common.dart';
import '../widgets/mileage_panel.dart';
import '../widgets/mileage_trace.dart';
import '../widgets/run_list_entry.dart';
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

  Future<void> load() async {
    final version = ++_loadVersion;
    if (_loadError) setState(() => _loadError = false);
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
    if (_loadError && _week == null) return LoadErrorPage(onRetry: load);
    final c = context.colors;
    final week = _week;
    final recordsFirst = switch (c.style) {
      AppThemeStyle.alpine ||
      AppThemeStyle.press ||
      AppThemeStyle.dusk ||
      AppThemeStyle.journal ||
      AppThemeStyle.plum => true,
      _ => false,
    };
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
              if (_loadError) RefreshErrorNotice(onRetry: load),
              const SizedBox(height: 8),
              if (_draft != null) ...[
                _draftCard(c),
                const SizedBox(height: 16),
              ],
              if (week != null)
                MileagePanel(
                  title: '本周里程'.tr,
                  km: week.$1,
                  seconds: week.$2,
                  count: week.$3,
                  calories: week.$4,
                  goal: _weeklyGoal,
                  buckets: _weekKm ?? const [],
                ),
              const SizedBox(height: 12),
              if (recordsFirst) ...[
                _recentSection(c),
                const SizedBox(height: 16),
              ],
              PacingGoalCard(
                openTraining: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MarathonTrainingPage(),
                  ),
                ),
                addRecord: _openManualEntry,
              ),
              if (_weekKm != null && c.style != AppThemeStyle.rhythm) ...[
                const SizedBox(height: 16),
                _weekChart(c, _weekKm!),
              ],
              if (!recordsFirst) ...[
                const SizedBox(height: 16),
                _recentSection(c),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(AppPalette c) => PageHeading(
    title: '数据统计'.tr,
    trailing: Semantics(
      container: true,
      excludeSemantics: true,
      label: '记录体重'.tr,
      button: true,
      onTap: _openBodyWeight,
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
              Flexible(
                child: Text(
                  '记录体重'.tr,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// 上次跑步未正常结束（进程被杀）时显示的恢复卡。
  Widget _draftCard(AppPalette c) {
    final record = _draft!.record;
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
                  '${record.distanceKm.toStringAsFixed(2)} km · '
                  '${formatDuration(Duration(seconds: record.durationS))}',
                  style: TextStyle(fontSize: 11, color: c.textSecondary),
                ),
                Text(
                  '平均速度 {0}'.trArgs([formatSpeedKmh(record.avgSpeedKmh)]),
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
    final today = DateTime.now().weekday - 1;
    final listDistances = switch (c.style) {
      AppThemeStyle.dark ||
      AppThemeStyle.dusk ||
      AppThemeStyle.blueprint ||
      AppThemeStyle.journal ||
      AppThemeStyle.press ||
      AppThemeStyle.plum => true,
      _ => false,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
          if (listDistances)
            WeekMileageLog(km: km, today: today)
          else
            WeekBars(km: km, todayIndex: today),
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
                  _runRow(r),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _runRow(RunRecord r) => RunListEntry(
    run: r,
    when: formatRunTime(r.start),
    onTap: () =>
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => DetailPage(record: r))),
  );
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
