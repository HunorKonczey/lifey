import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifey/core/health/health_controller.dart';
import 'package:lifey/core/health/vitals_import_controller.dart';
import 'package:lifey/core/theme/app_theme.dart';
import 'package:lifey/features/body/presentation/body_screen.dart';
import 'package:lifey/features/measurements/application/body_measurement_controller.dart';
import 'package:lifey/features/measurements/domain/body_measurement.dart';
import 'package:lifey/features/vitals/application/daily_vitals_controller.dart';
import 'package:lifey/features/vitals/domain/daily_vitals.dart';
import 'package:lifey/features/vitals/presentation/vitals_tab.dart';
import 'package:lifey/shared/widgets/charts/time_series_chart.dart';
import 'package:lifey/l10n/app_localizations.dart';
import 'package:lifey/l10n/localization_delegates.dart';
import 'package:material_ui/material_ui.dart';

/// docs/integrations/89 G3.4: the Body screen's Vitals tab. A resting HR card
/// and one HRV card per method, never one chart for both methods (D-G8, R6),
/// and the tab only appears for someone who imports vitals or has them.
class _Vitals extends DailyVitalsController {
  _Vitals(this.days);
  final List<DailyVitals> days;

  @override
  Stream<List<DailyVitals>> build() => Stream.value(days);
}

class _Health extends HealthController {
  _Health(this.on);
  final bool on;

  @override
  Future<bool> build() async => on;
}

class _Import extends VitalsImportController {
  _Import(this.enabled);
  final bool enabled;

  @override
  Future<VitalsImportStatus> build() async => VitalsImportStatus(enabled: enabled);
}

class _NoMeasurements extends BodyMeasurementController {
  @override
  Stream<List<BodyMeasurement>> build() => Stream.value(const []);
}

final _now = DateTime(2026, 11, 30, 18);

Future<void> _pump(
  WidgetTester tester,
  List<DailyVitals> days, {
  Widget? home,
  bool importOn = true,
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = const Size(411 * 2.625, 1400 * 2.625);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      dailyVitalsControllerProvider.overrideWith(() => _Vitals(days)),
      healthControllerProvider.overrideWith(() => _Health(true)),
      vitalsImportControllerProvider.overrideWith(() => _Import(importOn)),
      bodyMeasurementControllerProvider.overrideWith(_NoMeasurements.new),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home ?? Scaffold(body: VitalsTab(now: () => _now)),
    ),
  ));
  await tester.pumpAndSettle();
}

DailyVitals _day(int day, {int? restingHr, double? hrvMs, HrvMethod? method}) => DailyVitals(
      clientId: 'v$day',
      date: DateTime(2026, 11, day),
      restingHr: restingHr,
      hrvMs: hrvMs,
      hrvMethod: method,
    );

void main() {
  testWidgets('resting HR: the latest value, its day, the 30-day average and a chart', (tester) async {
    await _pump(tester, [
      _day(30, restingHr: 52),
      _day(29, restingHr: 54),
      _day(28, restingHr: 56),
    ]);

    expect(find.text('Resting heart rate'), findsOneWidget);
    expect(find.text('52'), findsOneWidget);
    expect(find.text('Latest · Nov 30'), findsOneWidget);
    expect(find.text('30-day average: 54 bpm'), findsOneWidget);
    expect(find.byType(TimeSeriesChart), findsOneWidget);
  });

  testWidgets('SDNN and RMSSD get a card and a chart each, with the note on why', (tester) async {
    await _pump(tester, [
      _day(27, hrvMs: 30, method: HrvMethod.sdnn),
      _day(28, hrvMs: 34, method: HrvMethod.sdnn),
      _day(29, hrvMs: 90, method: HrvMethod.rmssd),
      _day(30, hrvMs: 94, method: HrvMethod.rmssd),
    ]);

    expect(find.text('HRV (SDNN)'), findsOneWidget);
    expect(find.text('HRV (RMSSD)'), findsOneWidget);
    expect(find.text('30-day average: 32 ms'), findsOneWidget);
    expect(find.text('30-day average: 92 ms'), findsOneWidget);

    final charts = tester.widgetList<TimeSeriesChart>(find.byType(TimeSeriesChart)).toList();
    expect(charts, hasLength(2));
    // Neither chart carries a value of the other method.
    expect(charts.map((c) => c.points.map((p) => p.value).toList()), [
      [30, 34],
      [90, 94],
    ]);
    expect(find.text('SDNN and RMSSD measure HRV differently, so each has its own chart.'), findsOneWidget);
  });

  testWidgets('one method only: one HRV card, no note', (tester) async {
    await _pump(tester, [
      _day(29, hrvMs: 40, method: HrvMethod.rmssd),
      _day(30, hrvMs: 44, method: HrvMethod.rmssd),
    ]);

    expect(find.text('HRV (RMSSD)'), findsOneWidget);
    expect(find.text('HRV (SDNN)'), findsNothing);
    expect(find.textContaining('measure HRV differently'), findsNothing);
    expect(find.text('Resting heart rate'), findsNothing);
  });

  testWidgets('a single day says a trend needs two, instead of a one-point chart', (tester) async {
    await _pump(tester, [_day(30, restingHr: 52)]);

    expect(find.text('A trend needs at least two days'), findsOneWidget);
    expect(find.byType(TimeSeriesChart), findsNothing);
  });

  testWidgets('no vitals in the window: the empty state', (tester) async {
    await _pump(tester, const []);

    expect(find.text('No resting heart rate or HRV yet'), findsOneWidget);
  });

  testWidgets('Hungarian', (tester) async {
    await _pump(tester, [_day(29, restingHr: 54), _day(30, restingHr: 52)], locale: const Locale('hu'));

    expect(find.text('Nyugalmi pulzus'), findsOneWidget);
    expect(find.text('30 napos átlag: 53 bpm'), findsOneWidget);
  });

  group('Body screen', () {
    testWidgets('with the import on, the Vitals tab is offered and opens the cards, without a floating action',
        (tester) async {
      await _pump(tester, [_day(29, restingHr: 54), _day(30, restingHr: 52)], home: const BodyScreen());

      await tester.tap(find.text('Vitals'));
      await tester.pumpAndSettle();

      expect(find.text('Resting heart rate'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('without the import and without vitals, there is no Vitals tab', (tester) async {
      await _pump(tester, const [], home: const BodyScreen(), importOn: false);

      expect(find.text('Measurements'), findsOneWidget);
      expect(find.text('Vitals'), findsNothing);
    });

    testWidgets('vitals already stored keep the tab even with the import off', (tester) async {
      await _pump(tester, [_day(30, restingHr: 52)], home: const BodyScreen(), importOn: false);

      expect(find.text('Vitals'), findsOneWidget);
    });
  });
}
