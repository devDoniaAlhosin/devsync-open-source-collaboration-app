import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/ds_app_bar.dart';
import '../../../../core/widgets/ds_card.dart';
import '../../../../core/widgets/ds_empty_state.dart';
import '../../../../core/widgets/ds_icon_button.dart';
import '../../domain/entities/prompt_quality_metrics.dart';
import '../cubit/prompt_quality_cubit.dart';
import '../widgets/prompt_quality_trend.dart';

class PromptQualityScreen extends StatefulWidget {
  const PromptQualityScreen({super.key, this.metrics, this.cubit});

  /// Test/preview-only metrics. Production loads server-authorized aggregates.
  final PromptQualityMetrics? metrics;
  final PromptQualityCubit? cubit;

  @override
  State<PromptQualityScreen> createState() => _PromptQualityScreenState();
}

class _PromptQualityScreenState extends State<PromptQualityScreen> {
  PromptQualityCubit? _cubit;
  bool _ownsCubit = false;

  @override
  void initState() {
    super.initState();
    if (widget.metrics != null) return;

    _cubit = widget.cubit;
    if (_cubit == null && getIt.isRegistered<PromptQualityCubit>()) {
      _cubit = getIt<PromptQualityCubit>();
      _ownsCubit = true;
    }
    _cubit?.load();
  }

  @override
  void dispose() {
    if (_ownsCubit) _cubit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final previewMetrics = widget.metrics;
    if (previewMetrics != null) {
      return _buildForState(
        PromptQualityState(
          status: previewMetrics.versions.isEmpty
              ? PromptQualityStatus.empty
              : PromptQualityStatus.loaded,
          metrics: previewMetrics,
        ),
      );
    }

    final cubit = _cubit;
    if (cubit == null) {
      return _buildForState(
        const PromptQualityState(
          status: PromptQualityStatus.failure,
          errorMessage: 'Prompt quality analytics are unavailable.',
        ),
      );
    }
    return BlocBuilder<PromptQualityCubit, PromptQualityState>(
      bloc: cubit,
      builder: (_, state) => _buildForState(state),
    );
  }

  Widget _buildForState(PromptQualityState state) {
    if (state.isLoading || state.status == PromptQualityStatus.initial) {
      return _scaffold(body: const Center(child: CircularProgressIndicator()));
    }
    if (state.status == PromptQualityStatus.denied) {
      return _scaffold(
        body: const SafeArea(
          child: DsEmptyState(
            icon: AppIcons.shield,
            title: 'Developer access required',
            message: 'This dashboard is restricted to authorized matching developers.',
          ),
        ),
      );
    }
    if (state.status == PromptQualityStatus.failure) {
      return _scaffold(
        body: SafeArea(
          child: DsEmptyState(
            icon: AppIcons.info,
            title: 'Could not load prompt quality',
            message: state.errorMessage,
            actionLabel: _cubit == null ? null : 'Retry',
            onAction: _cubit?.load,
          ),
        ),
      );
    }

    final metrics = state.metrics;
    if (metrics == null || metrics.versions.isEmpty) {
      return _scaffold(
        body: SafeArea(
          child: DsEmptyState(
            icon: AppIcons.info,
            title: 'No data yet',
            message:
                'Generation telemetry and versioned feedback will appear here after matching activity.',
            actionLabel: _cubit == null ? null : 'Refresh',
            onAction: _cubit?.load,
          ),
        ),
      );
    }

    final latest = metrics.latestRatedVersion;
    return _scaffold(
      actions: [
        DsIconButton(
          icon: AppIcons.refresh,
          tooltip: 'Refresh prompt quality',
          onPressed: _cubit?.load,
        ),
      ],
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.screenPadding),
              children: [
                Text(
                  'Prompt quality',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.ds.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Feedback-based relevance across immutable matching prompt versions.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: context.ds.textMuted),
                ),
                const SizedBox(height: AppSpacing.lg),
                DsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        latest == null
                            ? 'Rated relevance unavailable'
                            : '${latest.label} rated relevance',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: context.ds.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        latest == null ? '—' : '${latest.relevance!.round()}%',
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.ds.accentText,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        latest == null
                            ? 'No valid like/skip feedback has been recorded yet.'
                            : '${latest.ratedCount} ratings · ${latest.likes} likes · ${latest.skips} skips · target ${metrics.relevanceTarget.round()}%',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.ds.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Rated relevance by prompt version',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: context.ds.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      PromptQualityTrend(metrics: metrics),
                      if (metrics.improvementPercentage case final improvement?) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Earliest to latest rated version: ${improvement >= 0 ? '+' : ''}${improvement.toStringAsFixed(0)}%.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.ds.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (metrics.averageMatchTime != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _MetricCard(
                    label: 'Average match generation time',
                    value: _formatDuration(metrics.averageMatchTime!),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Alert delivery timing is unavailable because the current notification system does not record reliable delivery timestamps.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.ds.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Scaffold _scaffold({required Widget body, List<Widget> actions = const []}) {
    return Scaffold(
      backgroundColor: context.ds.background,
      appBar: DsAppBar(
        title: 'Prompt quality',
        eyebrow: 'DEVELOPER',
        showBack: true,
        onBack: () => Navigator.of(context).maybePop(),
        actions: actions,
      ),
      body: body,
    );
  }

  String _formatDuration(Duration duration) {
    final seconds = duration.inMilliseconds / Duration.millisecondsPerSecond;
    return seconds < 10 ? '${seconds.toStringAsFixed(1)}s' : '${seconds.round()}s';
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return DsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: context.ds.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: context.ds.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
