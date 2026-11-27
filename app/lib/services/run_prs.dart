import 'dart:isolate';

import '../data/database.dart';
import '../models/run_record.dart';
import 'run_math.dart';

/// 个人纪录（PR）：最快 1/5/10 公里（由轨迹点滑窗计算）+ 最长单次。
class RunPrs {
  final double? best1kmSec;
  final double? best5kmSec;
  final double? best10kmSec;
  final RunRecord? longestRun;
  final RunRecord? longestDurationRun;

  const RunPrs({
    this.best1kmSec,
    this.best5kmSec,
    this.best10kmSec,
    this.longestRun,
    this.longestDurationRun,
  });
}

/// 按不可变的轨迹行缓存分段。每批读取、计算后只保留秒数。
class RunPrService {
  RunPrService({RunDatabase? database})
    : _database = database ?? RunDatabase.instance;
  static final RunPrService instance = RunPrService();

  static const _targets = [1000.0, 5000.0, 10000.0];
  static const _batchSize = 8;
  final RunDatabase _database;
  final _splits = <int, Map<double, double?>>{};
  final _provided = <String, Map<double, double>>{};
  late Object _rowNamespace = _database.rowNamespace;
  int _trackEpoch = 0;
  int _cacheRevision = 0;
  (int, int)? _cachedVersion;
  RunPrs? _cached;
  Future<void>? _pending;

  (int, int) get _version => (_database.runsRevision, _cacheRevision);

  void clearCache() {
    _splits.clear();
    _provided.clear();
    _trackEpoch = _database.trackEpoch;
    _rowNamespace = _database.rowNamespace;
    _cacheRevision++;
    _cached = null;
  }

  void _checkEpoch() {
    if (_rowNamespace != _database.rowNamespace) {
      clearCache();
    } else if (_trackEpoch != _database.trackEpoch) {
      // 无行号的外部提示不能跨删除复用。已经绑定的分段仅剔除消失的行。
      _provided.clear();
      _trackEpoch = _database.trackEpoch;
    }
  }

  Future<RunPrs> compute() async {
    while (true) {
      _checkEpoch();
      final version = _version;
      final cached = _cached;
      if (cached != null && version == _cachedVersion) return cached;
      // 同版本的统计页与开跑共用一次读取。写入、恢复或清缓存后，所有等待者
      // 都重新检查版本，不能把正在执行的旧读数交给新页面。
      await (_pending ??= _refresh(version)
          .whenComplete(() => _pending = null));
    }
  }

  Future<void> _refresh((int, int) version) async {
    final runs = await _database.listRuns();
    if (version != _version) return;

    RunRecord? longest;
    RunRecord? longestDuration;
    final activeIds = <int>{};
    final missing = <int, List<double>>{};
    for (final run in runs) {
      if (longest == null || run.distanceM > longest.distanceM) longest = run;
      if (longestDuration == null ||
          run.durationS > longestDuration.durationS) {
        longestDuration = run;
      }
      final provided = _provided.remove(run.sessionKey);
      final id = run.id;
      if (id == null || run.isManual || run.distanceM < _targets.first) {
        continue;
      }
      activeIds.add(id);
      final cached = _splits.putIfAbsent(id, () => {});
      for (final target in _targets.where((t) => t <= run.distanceM)) {
        final hint = provided?[target];
        final previous = cached[target];
        if (hint != null && (previous == null || hint < previous)) {
          cached[target] = hint;
        }
        if (!cached.containsKey(target)) (missing[id] ??= []).add(target);
      }
    }
    _splits.removeWhere((id, _) => !activeIds.contains(id));

    final pending = missing.keys.toList();
    for (var i = 0; i < pending.length; i += _batchSize) {
      final ids = pending.skip(i).take(_batchSize).toList();
      final results = await _calculateBatch(_database, {
        for (final id in ids) id: missing[id]!,
      });
      if (version != _version) return;
      for (final entry in results.entries) {
        _splits[entry.key]!.addAll(entry.value);
      }
    }

    double? bestOf(double target) {
      double? best;
      for (final cached in _splits.values) {
        final split = cached[target];
        if (split != null && (best == null || split < best)) best = split;
      }
      return best;
    }

    _cached = RunPrs(
      best1kmSec: bestOf(1000),
      best5kmSec: bestOf(5000),
      best10kmSec: bestOf(10000),
      longestRun: longest,
      longestDurationRun: longestDuration,
    );
    _cachedVersion = version;
  }

  void cacheSplit(String sessionKey, double targetM, double seconds) {
    _checkEpoch();
    final target = targetM == 1000 || targetM == 5000 ? targetM : 10000.0;
    final provided = _provided.putIfAbsent(sessionKey, () => {});
    final old = provided[target];
    if (old == null || seconds < old) {
      provided[target] = seconds;
      _cacheRevision++;
    }
  }
}

Future<Map<int, Map<double, double?>>> _calculateBatch(
  RunDatabase db,
  Map<int, List<double>> targets,
) async {
  final rows = await db.readPrPointRows(targets.keys.toList());
  return _inWorker(rows, targets);
}

// 单独的调用帧避免把 SQLite 连接或页面状态捕获到 isolate 的闭包中。
Future<Map<int, Map<double, double?>>> _inWorker(
  List<Map<String, Object?>> rows,
  Map<int, List<double>> targets,
) => Isolate.run(() {
  final result = <int, Map<double, double?>>{
    for (final entry in targets.entries)
      entry.key: {for (final t in entry.value) t: null},
  };
  var cursor = 0;
  while (cursor < rows.length) {
    final id = rows[cursor]['run_id'] as int;
    final points = <RunPoint>[];
    do {
      points.add(RunPoint.fromMap(rows[cursor++]));
    } while (cursor < rows.length && rows[cursor]['run_id'] == id);
    result[id] = _bestSplits(points, targets[id]!);
  }
  return result;
});

/// 单条轨迹内覆盖 [targetM] 米的最短用时（秒）。
/// 分段（暂停边界）内部做双指针滑窗；跨段包含暂停用时，不参与计算。
/// 旧记录（无 elapsed_ms）回退壁钟时间，暂停会被计入——对旧数据尽力而为。
double? bestSplitSeconds(List<RunPoint> points, double targetM) =>
    _bestSplits(points, [targetM])[targetM];

Map<double, double?> _bestSplits(List<RunPoint> points, List<double> targets) {
  final best = <double, double?>{for (final target in targets) target: null};
  var start = 0;
  for (var end = 1; end <= points.length; end++) {
    if (end < points.length && !points[end].startsSegment) continue;
    _updateSegment(points, start, end, best);
    start = end;
  }
  return best;
}

void _updateSegment(
  List<RunPoint> points,
  int start,
  int end,
  Map<double, double?> best,
) {
  final length = end - start;
  if (length < 2) return;
  var hasElapsed = true;
  for (var i = start; i < end; i++) {
    if (points[i].elapsedMs == null) {
      hasElapsed = false;
      break;
    }
  }
  // 1/5/10 km 共用本段的累计距离与用时，每一对 GPS 坐标只求一次距离。
  final distances = List<double>.filled(length, 0);
  final seconds = List<double>.filled(length, 0);
  for (var i = 1; i < length; i++) {
    final a = points[start + i - 1], b = points[start + i];
    final meters = RunMath.haversineM(a.lat, a.lng, b.lat, b.lng);
    final ms = hasElapsed
        ? b.elapsedMs! - a.elapsedMs!
        : b.time.difference(a.time).inMilliseconds;
    if (meters < 0 || ms < 0) return;
    distances[i] = distances[i - 1] + meters;
    seconds[i] = seconds[i - 1] + ms / 1000;
  }
  for (final target in best.keys) {
    if (distances.last < target) continue;
    var fastest = best[target];
    var left = 0;
    for (var right = 1; right < length; right++) {
      while (left < right && distances[right] - distances[left] >= target) {
        final elapsed = seconds[right] - seconds[left];
        if (elapsed > 0 && (fastest == null || elapsed < fastest)) {
          fastest = elapsed;
        }
        left++;
      }
    }
    best[target] = fastest;
  }
}
