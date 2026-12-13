import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/calendar.dart';
import '../core/i18n.dart';
import '../widgets/load_error_page.dart';
import '../data/database.dart';
import '../models/run_record.dart';
import '../services/app_data.dart';
import '../widgets/common.dart';
import '../widgets/mileage_panel.dart';
import '../widgets/run_list_entry.dart';
import 'detail_page.dart';
import 'home_page.dart' show formatRunTime;

/// 跑步历史：月度汇总（可切换月份）+ 按周分组列表。
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  _HistoryMonth? _data;
  late DateTime _month = _thisMonth();
  int get _year => _month.year;
  static DateTime _thisMonth() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  bool _loadError = false;
  int _loadVersion = 0;
  bool _followingCurrentMonth = true;

  @override
  void initState() {
    super.initState();
    _load();
    AppData.instance.addListener(_onDataChanged);
  }

  @override
  void dispose() {
    AppData.instance.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() => _load();

  Future<void> _load() async {
    final version = ++_loadVersion;
    final requested = _followingCurrentMonth ? _thisMonth() : _month;
    if (requested != _month || _loadError) {
      setState(() {
        _month = requested;
        _loadError = false;
      });
    }
    try {
      final (runs, hasRuns) = await RunDatabase.instance.historyMonth(
        requested,
      );
      if (!mounted || version != _loadVersion) return;
      setState(() => _data = _HistoryMonth(requested, runs, hasRuns));
    } catch (_) {
      if (mounted && version == _loadVersion) setState(() => _loadError = true);
    }
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_year, _month.month + delta);
      _followingCurrentMonth = _month == _thisMonth();
    });
    _load();
  }

  bool get _isEnglish => LocaleController.instance.isEnglish;

  String _monthTitle() => _isEnglish
      ? '${enMonthAbbr[_month.month - 1]} $_year'
      : '$_year年${_month.month}月';

  String _monthShort() =>
      _isEnglish ? enMonthAbbr[_month.month - 1] : '${_month.month} 月';

  String _monthGroupTitle() => _isEnglish
      ? '${enMonthAbbr[_month.month - 1]} $_year'
      : '$_year 年 ${_month.month} 月';

  String _emptyMonthText() => _isEnglish
      ? 'No runs in ${enMonthAbbr[_month.month - 1]} $_year'
      : '$_year 年 ${_month.month} 月没有跑步记录';

  @override
  Widget build(BuildContext context) {
    context.watch<LocaleController>();
    if (_loadError && _data == null) {
      return LoadErrorPage(onRetry: _load, showBack: true, title: '跑步记录'.tr);
    }
    final c = context.colors;
    final data = _data?.month == _month ? _data : null;
    final isCurrentMonth = _month == _thisMonth();
    return Scaffold(
      body: Backdrop(
        child: SafeArea(
          top: false,
          bottom: false,
          child: CustomScrollView(
            physics: dampedPhysics,
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  AppLayout.gutter,
                  MediaQuery.paddingOf(context).top + 8,
                  AppLayout.gutter,
                  tabScrollBottomPadding(context),
                ),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              if (Navigator.canPop(context)) const BackButton(),
                              Expanded(
                                child: PageHeading(
                                  title: '跑步记录'.tr,
                                  kicker: 'RUN',
                                  trailing: _monthSwitcher(c, isCurrentMonth),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (_loadError) RefreshErrorNotice(onRetry: _load),
                          if (data != null)
                            MileagePanel(
                              key: const ValueKey('history-month-card'),
                              title: _monthTitle(),
                              km: data.km,
                              seconds: data.seconds,
                              count: data.count,
                              buckets: data.dailyKm,
                            ),
                          const SizedBox(height: 16),
                          if (data == null && !_loadError)
                            Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: c.accent,
                              ),
                            )
                          else if (data != null && data.count == 0)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 32),
                              child: Text(
                                data.hasRuns ? _emptyMonthText() : '暂无跑步记录'.tr,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: c.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (data != null)
                      for (final group in data.groups.values) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _sectionHead(c, group),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.only(bottom: 14),
                          sliver: DecoratedSliver(
                            decoration: cardDecoration(c),
                            sliver: SliverPadding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppLayout.inset,
                              ),
                              sliver: SliverList.builder(
                                itemCount: group.runs.length,
                                itemBuilder: (context, i) => Column(
                                  children: [
                                    if (i > 0)
                                      Divider(height: 1, color: c.divider),
                                    _row(group.runs[i]),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _monthSwitcher(AppPalette c, bool isCurrentMonth) {
    return SegmentedContainer(
      key: const ValueKey('history-month-switcher'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _arrow(
            c,
            Icons.chevron_left_rounded,
            '上个月'.tr,
            () => _shiftMonth(-1),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              _monthShort(),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
          ),
          _arrow(
            c,
            Icons.chevron_right_rounded,
            '下个月'.tr,
            isCurrentMonth ? null : () => _shiftMonth(1),
          ),
        ],
      ),
    );
  }

  Widget _arrow(
    AppPalette c,
    IconData icon,
    String label,
    VoidCallback? onTap,
  ) {
    return IconButton(
      tooltip: label,
      onPressed: onTap,
      icon: Icon(
        icon,
        size: 18,
        color: onTap == null ? c.textMuted : c.textPrimary,
      ),
    );
  }

  Widget _sectionHead(AppPalette c, _HistoryGroup group) {
    final title = group.title.isEmpty ? _monthGroupTitle() : group.title.tr;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(title, style: sectionStyle(c, size: 14)),
          Text(
            '${group.km.toStringAsFixed(1)} km · ${group.runs.length} ${'次'.tr}',
            style: TextStyle(fontSize: 11, color: c.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _row(RunRecord r) => RunListEntry(
    run: r,
    when: formatRunTime(r.start),
    onTap: () =>
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => DetailPage(record: r))),
  );
}

class _HistoryMonth {
  _HistoryMonth(this.month, List<RunRecord> runs, this.hasRuns)
    : count = runs.length,
      dailyKm = List.filled(DateTime(month.year, month.month + 1, 0).day, 0) {
    final now = DateTime.now();
    final current = month.year == now.year && month.month == now.month;
    final monday = Calendar.monday(Calendar.day(now));
    final lastMonday = Calendar.addDays(monday, -7);
    for (final run in runs) {
      var title = '';
      if (current) {
        if (!run.start.isBefore(monday)) {
          title = '本周';
        } else if (!run.start.isBefore(lastMonday)) {
          title = '上周';
        } else {
          title = '更早';
        }
      }
      final group = groups.putIfAbsent(title, () => _HistoryGroup(title));
      group.runs.add(run);
      dailyKm[run.start.day - 1] += run.distanceKm;
      group.km += run.distanceKm;
      km += run.distanceKm;
      seconds += run.durationS;
    }
  }

  final DateTime month;
  final bool hasRuns;
  final int count;
  final List<double> dailyKm;
  final groups = <String, _HistoryGroup>{};
  double km = 0;
  int seconds = 0;
}

class _HistoryGroup {
  _HistoryGroup(this.title);
  final String title;
  final runs = <RunRecord>[];
  double km = 0;
}
