import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/lifey_format.dart';
import '../../../core/health/health_controller.dart';
import '../../../core/health/vitals_import_controller.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/charts/time_series_chart.dart';
import '../../../shared/widgets/ds/lifey_card.dart';
import '../../../shared/widgets/ds/metric_value.dart';
import '../../../shared/widgets/empty_view.dart';
import '../../../shared/widgets/error_view.dart';
import '../application/daily_vitals_controller.dart';
import '../domain/vitals_trend.dart';

/// Whether the Body screen shows its Vitals tab (docs/integrations/89 G3.4):
/// while the vitals import is on, or while there are vitals to show. A user
/// who never imports vitals gets no empty tab, as for the Today sleep tile.
final vitalsTabVisibleProvider = Provider<bool>((ref) {
  final healthOn = ref.watch(healthControllerProvider).value ?? false;
  final importOn = healthOn && (ref.watch(vitalsImportControllerProvider).value?.enabled ?? false);
  final hasData = ref.watch(dailyVitalsControllerProvider).value?.isNotEmpty ?? false;
  return importOn || hasData;
});

/// The Vitals tab of the Body screen (docs/integrations/89 G3.4, D-G8): a
/// 30-day resting heart rate card and one HRV card per measuring method. An
/// SDNN value and an RMSSD value never share a chart (R6). No Scaffold of its
/// own — the Body screen owns the app bar.
class VitalsTab extends ConsumerWidget {
  const VitalsTab({super.key, this.now});

  /// The clock, for the window's last day — injectable for tests.
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(dailyVitalsControllerProvider);
    final bottomPad = MediaQuery.paddingOf(context).bottom + AppSpacing.s32;
    Future<void> refresh() => ref.read(dailyVitalsControllerProvider.notifier).refresh();

    return RefreshIndicator(
      onRefresh: refresh,
      child: state.when(
        data: (all) {
          final trends = vitalsTrends(all, (now ?? DateTime.now)());
          if (trends.isEmpty) {
            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverFillRemaining(
                  child: EmptyView(
                    icon: Icons.monitor_heart_rounded,
                    title: l10n.vitalsEmptyTitle,
                    subtitle: l10n.vitalsEmptyMessage,
                    color: context.metricColors.heart,
                  ),
                ),
              ],
            );
          }
          return _Cards(trends: trends, bottomPad: bottomPad);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(error: error, onRetry: refresh),
      ),
    );
  }
}

class _Cards extends StatelessWidget {
  const _Cards({required this.trends, required this.bottomPad});

  final VitalsTrends trends;
  final double bottomPad;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final p = context.palette;
    final colors = context.metricColors;
    final restingHr = trends.restingHr;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(AppSpacing.screen, AppSpacing.s8, AppSpacing.screen, bottomPad),
      children: [
        if (restingHr != null)
          VitalsTrendCard(
            title: l10n.vitalsRestingHrTitle,
            series: restingHr,
            unit: l10n.statUnitBpm,
            color: colors.heart,
            withUnit: l10n.vitalsBpmValue,
          ),
        if (trends.hrv.isNotEmpty) ...[
          for (final (i, MapEntry(key: method, value: series)) in trends.hrv.entries.indexed) ...[
            if (i > 0 || restingHr != null) const SizedBox(height: AppSpacing.s16),
            VitalsTrendCard(
              title: l10n.vitalsHrvTitle(method.wire),
              series: series,
              unit: 'ms',
              color: colors.water,
              withUnit: l10n.vitalsMsValue,
            ),
          ],
          if (trends.hrv.length > 1) ...[
            const SizedBox(height: AppSpacing.s12),
            Text(
              l10n.vitalsMethodsApartNote,
              style: Theme.of(context).textTheme.bodySmall!.copyWith(color: p.text2),
            ),
          ],
        ],
      ],
    );
  }
}

/// One vitals line over the window: the newest value large, its day, the
/// window average, and the chart once there are two days to connect.
class VitalsTrendCard extends StatelessWidget {
  const VitalsTrendCard({
    super.key,
    required this.title,
    required this.series,
    required this.unit,
    required this.color,
    required this.withUnit,
  });

  final String title;
  final VitalsSeries series;

  /// Shown after the big number ("bpm", "ms").
  final String unit;
  final Color color;

  /// Formats a value with its unit for the tooltip and the average line.
  final String Function(String value) withUnit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final f = LifeyFormat.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    String number(double v) => f.decimal(v, 0);

    return LifeyCard.hero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: t.titleSmall),
          const SizedBox(height: AppSpacing.s8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              MetricValue(value: number(series.latest.value), unit: unit, size: 48, color: color),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                  child: Text(
                    l10n.vitalsLatestSubline(f.shortDate(series.latest.date)),
                    style: t.bodySmall!.copyWith(color: p.text2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            l10n.vitalsAverageSubline(kVitalsTrendDays, withUnit(number(series.average))),
            style: t.bodySmall!.copyWith(color: p.text2),
          ),
          const SizedBox(height: AppSpacing.s16),
          if (series.points.length < 2)
            Text(l10n.vitalsNotEnoughForTrend, style: t.bodyMedium!.copyWith(color: p.text2))
          else
            TimeSeriesChart(
              points: [for (final pt in series.points) TimeSeriesPoint(date: pt.date, value: pt.value)],
              dateLabelBuilder: f.shortDate,
              valueLabelBuilder: (v) => withUnit(number(v)),
              axisLabelBuilder: number,
              accentColor: color,
              height: 160,
              gradientFill: true,
              showPoints: false,
              highlightLast: true,
            ),
        ],
      ),
    );
  }
}
