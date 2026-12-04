import 'package:devsync_open_source_collaboration_app/app/app_routes.dart';
import 'package:devsync_open_source_collaboration_app/core/theme/app_animations.dart';
import 'package:devsync_open_source_collaboration_app/core/theme/app_colors.dart';
import 'package:devsync_open_source_collaboration_app/core/theme/app_spacing.dart';
import 'package:devsync_open_source_collaboration_app/core/widgets/ds_card.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/data/models/insights_data.dart';
import 'package:flutter/material.dart';

/// DevSync in-app collaboration stats (requests, projects, connections).
class DevSyncActivityCard extends StatelessWidget {
  const DevSyncActivityCard({super.key, required this.activity});

  final DevSyncActivity activity;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ds = context.ds;
    final hint = activity.connections == 0 && activity.requestsSent == 0
        ? 'Send a request from Discover or Matches to grow your network.'
        : 'Connected = accepted joins on projects you own or join.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'IN THE APP',
          style: textTheme.labelSmall?.copyWith(
            color: ds.accentText,
            fontWeight: FontWeight.w800,
            fontSize: 10,
            letterSpacing: 1.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Requests, projects, and connections',
          style: textTheme.bodySmall?.copyWith(color: ds.textMuted),
        ),
        const SizedBox(height: AppSpacing.md),
        DsCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          borderRadius: AppSpacing.radiusXl,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _Metric(
                      value: activity.requestsSent,
                      label: 'Sent',
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.requests),
                    ),
                  ),
                  _VDiv(),
                  Expanded(
                    child: _Metric(
                      value: activity.requestsReceived,
                      label: 'Received',
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.requests),
                    ),
                  ),
                  _VDiv(),
                  Expanded(
                    child: _Metric(
                      value: activity.requestsAccepted,
                      label: 'Accepted',
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.requests),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Divider(height: 1, color: ds.border),
              ),
              Row(
                children: [
                  Expanded(
                    child: _Metric(
                      value: activity.projectsOwned,
                      label: 'Projects',
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.projects),
                    ),
                  ),
                  _VDiv(),
                  Expanded(
                    child: _Metric(
                      value: activity.connections,
                      label: 'Connected',
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.requests),
                    ),
                  ),
                  _VDiv(),
                  Expanded(
                    child: _Metric(
                      value: activity.requestsPending,
                      label: 'Pending',
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.requests),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  hint,
                  style: textTheme.bodySmall?.copyWith(
                    color: ds.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VDiv extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 36,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: context.ds.border,
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.value,
    required this.label,
    this.onTap,
  });

  final int value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ds = context.ds;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: value),
              duration: AppAnimations.score,
              curve: AppAnimations.emphasized,
              builder: (_, v, _) => Text(
                '$v',
                style: textTheme.headlineSmall?.copyWith(
                  color: AppColors.teal,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: ds.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
