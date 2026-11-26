import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:runtrail/services/marathon_training_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // activePlan 读取用户偏好的计划 ID，测试环境需 mock 插件通道。
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  test('厦门马拉松计划覆盖完整日期且包含比赛', () async {
    final tasks = await MarathonTrainingService.load();
    expect(tasks.length, 80);
    expect(tasks.first.date, '2026-10-23');
    expect(tasks.last.date, '2027-01-10');
    expect(tasks.last.type, 'RACE');
    expect(tasks.last.km, closeTo(42.195, 0.001));
    expect(tasks.map((e) => e.date).toSet().length, 80);
    expect(tasks.where((e) => e.km < 0), isEmpty);
    expect(
      tasks.where((e) => e.isRun && e.easyPace == null && e.type != 'RACE'),
      isEmpty,
    );
  });

  test('从 11 月 23 日起的七周跑量与新版排期一致', () async {
    final tasks = await MarathonTrainingService.load();
    final start = DateTime.utc(2026, 11, 23);
    final totals = List<double>.filled(7, 0);
    final byDate = {for (final task in tasks) task.date: task};
    for (final task in tasks.where((task) => task.type != 'RACE')) {
      final day = DateTime.parse('${task.date}T00:00:00Z');
      if (day.isBefore(start)) continue;
      totals[day.difference(start).inDays ~/ 7] += task.km;
    }
    expect(totals, [34, 36, 41, 45, 32, 23, 10]);
    expect(byDate['2026-11-23']!.km, 11);
    expect(byDate['2026-11-24']!.type, 'REST');
    expect(byDate['2026-11-25']!.km, 5);
    expect(byDate['2026-11-27']!.km, 5);
    expect(byDate['2026-11-29']!.km, 13);
    expect(byDate['2026-12-20']!.km, 28);
    expect(await MarathonTrainingService.completed(), isEmpty);
  });
}
