import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

import '../../../core/theme/colors.dart';

/// A single label/value pair inside [VehicleSummaryCard].
class VehicleSummaryMetric {
  final String label;
  final String value;
  final Color? valueColor;

  const VehicleSummaryMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });
}

/// Presentational vehicle card shared by the Vehicles list and the dashboard.
///
/// It never watches providers; callers pass the expiry map and metrics.
/// Layout: identity row, one row of four metrics, one row of compact expiry
/// chips. Falls back to a 2x2 metric grid on very narrow screens or large text.
class VehicleSummaryCard extends StatelessWidget {
  final String regNo;
  final String type;
  final IconData icon;
  final List<VehicleSummaryMetric> metrics;
  final Map<String, int?> expiry;
  final VoidCallback? onTap;

  const VehicleSummaryCard({
    super.key,
    required this.regNo,
    required this.type,
    required this.icon,
    required this.metrics,
    this.expiry = const {},
    this.onTap,
  });

  static const _expiryOrder = ['insurance', 'fitness', 'tax'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth < 340 || textScale > 1.3;
              final chips = _buildExpiryChips(context, theme);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Row 1: icon, reg no + type, chevron.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(icon,
                          color: theme.colorScheme.primary, size: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              regNo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              type,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (onTap != null)
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                  if (metrics.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    if (compact)
                      _CompactMetricGrid(metrics: metrics)
                    else
                      _MetricRow(metrics: metrics),
                  ],
                  if (chips.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(children: _withGaps(chips, 4)),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _buildExpiryChips(BuildContext context, ThemeData theme) {
    final l10n = AppLocalizations.of(context)!;
    final semantic = theme.extension<AppSemanticColors>();
    final chips = <Widget>[];

    for (final key in _expiryOrder) {
      final days = expiry[key];
      if (days == null) continue;

      final Color color;
      if (days <= 7) {
        color = semantic?.danger ?? AppColors.danger;
      } else if (days <= 30) {
        color = semantic?.warning ?? AppColors.warning;
      } else {
        color = semantic?.success ?? AppColors.success;
      }

      final String shortLabel = switch (key) {
        'insurance' => l10n.expiryInsuranceShort,
        'fitness' => l10n.expiryFitnessShort,
        _ => l10n.expiryTaxShort,
      };
      final String daysLabel = days < 0
          ? l10n.expiryExpiredShort
          : l10n.expiryDaysChip(days);

      chips.add(
        Expanded(
          child: Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: color),
            ),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$shortLabel $daysLabel',
                maxLines: 1,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return chips;
  }

  List<Widget> _withGaps(List<Widget> children, double gap) {
    if (children.length < 2) return children;
    final result = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) result.add(SizedBox(width: gap));
      result.add(children[i]);
    }
    return result;
  }
}

class _MetricRow extends StatelessWidget {
  final List<VehicleSummaryMetric> metrics;

  const _MetricRow({required this.metrics});

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < metrics.length; i++) {
      if (i > 0) children.add(const SizedBox(width: 8));
      children.add(Expanded(child: _MetricBlock(metric: metrics[i])));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

class _CompactMetricGrid extends StatelessWidget {
  final List<VehicleSummaryMetric> metrics;

  const _CompactMetricGrid({required this.metrics});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < metrics.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 4));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _MetricBlock(metric: metrics[i])),
            if (i + 1 < metrics.length) ...[
              const SizedBox(width: 8),
              Expanded(child: _MetricBlock(metric: metrics[i + 1])),
            ],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
  }
}

class _MetricBlock extends StatelessWidget {
  final VehicleSummaryMetric metric;

  const _MetricBlock({required this.metric});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          metric.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            metric.value,
            maxLines: 1,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: metric.valueColor,
            ),
          ),
        ),
      ],
    );
  }
}

/// Compact insurance/fitness/tax badges used on vehicle cards.
///
/// Kept for callers that still want the labelled badge row; the summary card
/// now uses inline chips instead.
class VehicleExpiryBadges extends StatelessWidget {
  final Map<String, int?> expiry;

  const VehicleExpiryBadges({super.key, required this.expiry});

  static const _order = ['insurance', 'fitness', 'tax'];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final semantic = theme.extension<AppSemanticColors>();
    final badges = <Widget>[];

    for (final key in _order) {
      final days = expiry[key];
      if (days == null) continue;

      final String label;
      final Color color;
      if (days <= 7) {
        color = semantic?.danger ?? AppColors.danger;
        label = key == 'insurance'
            ? l10n.expiryInsuranceShort
            : key == 'fitness'
                ? l10n.expiryFitnessShort
                : l10n.expiryTaxShort;
      } else if (days <= 30) {
        color = semantic?.warning ?? AppColors.warning;
        label = key == 'insurance'
            ? l10n.expiryInsuranceShort
            : key == 'fitness'
                ? l10n.expiryFitnessShort
                : l10n.expiryTaxShort;
      } else {
        color = semantic?.success ?? AppColors.success;
        label = key == 'insurance'
            ? l10n.expiryInsuranceShort
            : key == 'fitness'
                ? l10n.expiryFitnessShort
                : l10n.expiryTaxShort;
      }

      final status = days < 0 ? l10n.expiryExpired : l10n.expiryDaysLeft(days);

      badges.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color),
          ),
          child: Text(
            '$label · $status',
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    if (badges.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 4,
      runSpacing: 4,
      children: badges,
    );
  }
}
