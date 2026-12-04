import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/ds_card.dart';

class AiAnalyticsTrendChart extends StatelessWidget {
  const AiAnalyticsTrendChart({
    super.key,
    required this.trendValues,
    required this.trendDates,
  });

  final List<double> trendValues;
  final List<DateTime> trendDates;

  @override
  Widget build(BuildContext context) {
    final ds = context.ds;

    return DsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Feedback trend',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Positive ratings by day.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: ds.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (trendValues.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Text(
                'Your ratings do not include dates yet. New ratings will appear here.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: ds.textMuted),
              ),
            )
          else ...[
            SizedBox(
              height: 156,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < trendValues.length; i++)
                      SizedBox(
                        width: 44,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            SizedBox(
                              height: 112,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  width: 24,
                                  height: _barHeight(i),
                                  decoration: BoxDecoration(
                                    color: AppColors.teal,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(AppSpacing.radiusSm),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              i < trendDates.length
                                  ? _dateLabel(trendDates[i])
                                  : '—',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: ds.textMuted),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (trendDates.length < 2) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Rate matches on another day to compare your trend.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: ds.textMuted),
              ),
            ],
          ],
        ],
      ),
    );
  }

  double _barHeight(int index) {
    final maxValue = trendValues.reduce((a, b) => a > b ? a : b);
    if (maxValue <= 0) return 4;
    return (trendValues[index] / maxValue * 104).clamp(4, 104).toDouble();
  }

  String _dateLabel(DateTime date) => '${date.month}/${date.day}';
}
