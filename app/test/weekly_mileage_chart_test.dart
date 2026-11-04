import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/widgets/weekly_mileage_chart.dart';

const _weeks = <(String, double)>[
  ('9/14', 0),
  ('9/21', 3.25),
  ('9/28', 8),
  ('10/5', 12.34),
  ('10/12', 0.1),
  ('10/19', 25.68),
  ('10/26', 100.04),
  ('11/2', 42.195),
];

Future<void> _pumpChart(
  WidgetTester tester, {
  List<(String, double)> weeks = _weeks,
  AppPalette palette = AppPalette.light,
  double width = 400,
  double scale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: WeeklyMileageChart(weeks: weeks, palette: palette),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows a one-decimal value for every week, including zero', (
    tester,
  ) async {
    await _pumpChart(tester);

    for (var i = 0; i < _weeks.length; i++) {
      final value = _weeks[i].$2.toStringAsFixed(1);
      expect(
        tester
            .widget<Text>(find.byKey(ValueKey('weekly-mileage-value-$i')))
            .data,
        value,
      );
      final semantics = tester.widget<Semantics>(
        find.byKey(ValueKey('weekly-mileage-semantics-$i')),
      );
      expect(semantics.properties.label, '${_weeks[i].$1}, $value km');
    }
    expect(
      tester.getSize(find.byKey(const ValueKey('weekly-mileage-bar-0'))).height,
      4,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('weekly-mileage-bar-6'))).height,
      78,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty history displays eight zero-distance weeks', (
    tester,
  ) async {
    await _pumpChart(
      tester,
      weeks: [for (final (date, _) in _weeks) (date, 0)],
    );

    expect(find.text('0.0'), findsNWidgets(8));
    for (var i = 0; i < 8; i++) {
      expect(
        tester.getSize(find.byKey(ValueKey('weekly-mileage-bar-$i'))).height,
        4,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty series has no invalid chart layout', (tester) async {
    await _pumpChart(tester, weeks: const []);
    expect(find.byKey(const ValueKey('weekly-mileage-scroll')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid distances cannot produce negative or non-finite bars', (
    tester,
  ) async {
    await _pumpChart(
      tester,
      weeks: const [
        ('9/14', -1),
        ('9/21', double.nan),
        ('9/28', double.infinity),
      ],
    );
    expect(find.text('0.0'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  for (final (name, palette) in [
    ('light', AppPalette.light),
    ('dark', AppPalette.dark),
    ('editorial', AppPalette.editorial),
  ]) {
    testWidgets('$name keeps distance labels readable at narrow widths', (
      tester,
    ) async {
      await _pumpChart(
        tester,
        width: 220,
        scale: 2,
        palette: palette,
        weeks: [
          for (var i = 0; i < 8; i++) ('Sep ${14 + i}', i == 7 ? 99999.9 : 0),
        ],
      );

      final chart = find.byKey(const ValueKey('weekly-mileage-scroll'));
      final value = find.byKey(const ValueKey('weekly-mileage-value-7'));
      final text = tester.widget<Text>(value);
      expect(text.data, '99999.9');
      expect(text.style?.color, palette.textPrimary);
      expect(find.byType(FittedBox), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.drag(chart, const Offset(-4000, 0));
      await tester.pumpAndSettle();
      final viewport = tester.getRect(chart);
      final valueBounds = tester.getRect(value);
      expect(valueBounds.left, greaterThanOrEqualTo(viewport.left));
      expect(valueBounds.right, lessThanOrEqualTo(viewport.right));
      expect(tester.takeException(), isNull);

      final currentBar = tester.widget<Container>(
        find.byKey(const ValueKey('weekly-mileage-bar-7')),
      );
      expect((currentBar.decoration as BoxDecoration).color, palette.accent);
    });
  }
}
