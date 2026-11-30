import '../../../core/utils/date_math.dart';
import 'daily_vitals.dart';

/// One day's value in a vitals trend.
typedef VitalsPoint = ({DateTime date, double value});

/// One trend line: its days oldest first, the newest value and the average.
class VitalsSeries {
  VitalsSeries(this.points)
      : assert(points.isNotEmpty),
        latest = points.last,
        average = points.map((p) => p.value).reduce((a, b) => a + b) / points.length;

  final List<VitalsPoint> points;
  final VitalsPoint latest;
  final double average;
}

/// The vitals trends for the last [days] days (docs/integrations/89 G3.4,
/// D-G8): a resting-HR line, and one HRV line **per method**. An SDNN day
/// and an RMSSD day never share a line, because the two numbers measure
/// different things (R6); a series is null when the window has no day of it.
class VitalsTrends {
  const VitalsTrends({this.restingHr, this.hrv = const {}});

  final VitalsSeries? restingHr;

  /// Keyed by method, in [HrvMethod] order, only the methods with data.
  final Map<HrvMethod, VitalsSeries> hrv;

  bool get isEmpty => restingHr == null && hrv.isEmpty;
}

/// How many days the trend cards cover.
const kVitalsTrendDays = 30;

/// Builds [VitalsTrends] from [all] for the [days] days ending on [today]'s
/// local date, inclusive.
VitalsTrends vitalsTrends(List<DailyVitals> all, DateTime today, {int days = kVitalsTrendDays}) {
  final end = DateTime(today.year, today.month, today.day);
  final start = addDays(end, -(days - 1));
  final inWindow = [
    for (final d in all)
      if (!d.date.isBefore(start) && !d.date.isAfter(end)) d,
  ]..sort((a, b) => a.date.compareTo(b.date));

  final restingHr = <VitalsPoint>[
    for (final d in inWindow)
      if (d.restingHr != null) (date: d.date, value: d.restingHr!.toDouble()),
  ];
  final hrv = <HrvMethod, VitalsSeries>{};
  for (final method in HrvMethod.values) {
    final points = <VitalsPoint>[
      for (final d in inWindow)
        if (d.hrvMethod == method && d.hrvMs != null) (date: d.date, value: d.hrvMs!),
    ];
    if (points.isNotEmpty) hrv[method] = VitalsSeries(points);
  }
  return VitalsTrends(restingHr: restingHr.isEmpty ? null : VitalsSeries(restingHr), hrv: hrv);
}
