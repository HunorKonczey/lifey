import 'package:flutter_test/flutter_test.dart';
import 'package:lifey/features/vitals/domain/daily_vitals.dart';
import 'package:lifey/features/vitals/domain/vitals_trend.dart';

/// docs/integrations/89 G3.4 (D-G8): the trend series behind the vitals
/// cards. One HRV series per method, so an SDNN day and an RMSSD day never
/// land on one line (R6).
void main() {
  final today = DateTime(2026, 11, 30, 18);

  test('the window is the last 30 days including today, oldest first', () {
    final trends = vitalsTrends([
      _day(30, restingHr: 50),
      _day(1, restingHr: 60), // 2026-11-01: 30 days back from the 30th, just inside
      _day(31, month: 10, restingHr: 70), // 2026-10-31: outside
      _day(15, restingHr: 55),
    ], today);

    expect(trends.restingHr!.points.map((p) => p.date),
        [DateTime(2026, 11, 1), DateTime(2026, 11, 15), DateTime(2026, 11, 30)]);
    expect(trends.restingHr!.latest.value, 50);
    expect(trends.restingHr!.average, 55);
  });

  test('HRV is split by method: each series holds only its own method\'s days', () {
    final trends = vitalsTrends([
      _day(20, hrvMs: 30, method: HrvMethod.sdnn),
      _day(21, hrvMs: 90, method: HrvMethod.rmssd),
      _day(22, hrvMs: 34, method: HrvMethod.sdnn),
      _day(23, hrvMs: 94, method: HrvMethod.rmssd),
    ], today);

    expect(trends.hrv.keys, [HrvMethod.sdnn, HrvMethod.rmssd]);
    expect(trends.hrv[HrvMethod.sdnn]!.points.map((p) => p.value), [30, 34]);
    expect(trends.hrv[HrvMethod.sdnn]!.average, 32);
    expect(trends.hrv[HrvMethod.rmssd]!.points.map((p) => p.value), [90, 94]);
    expect(trends.restingHr, isNull);
  });

  test('a method with no day in the window has no series', () {
    final trends = vitalsTrends([_day(29, restingHr: 52, hrvMs: 48, method: HrvMethod.rmssd)], today);

    expect(trends.hrv.keys, [HrvMethod.rmssd]);
    expect(trends.isEmpty, isFalse);
  });

  test('nothing in the window is empty', () {
    expect(vitalsTrends([_day(1, month: 9, restingHr: 52)], today).isEmpty, isTrue);
    expect(vitalsTrends(const [], today).isEmpty, isTrue);
  });
}

DailyVitals _day(int day, {int month = 11, int? restingHr, double? hrvMs, HrvMethod? method}) => DailyVitals(
      clientId: 'v-$month-$day',
      date: DateTime(2026, month, day),
      restingHr: restingHr,
      hrvMs: hrvMs,
      hrvMethod: method,
    );
