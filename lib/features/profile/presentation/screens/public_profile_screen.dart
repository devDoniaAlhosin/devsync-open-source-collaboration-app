import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/app_routes.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/ds_app_bar.dart';
import '../../../../core/widgets/ds_chip.dart';
import '../../../../core/widgets/ds_empty_state.dart';
import '../../../../core/widgets/ds_fade_switch.dart';
import '../../../../core/widgets/ds_info_row.dart';
import '../../../../core/widgets/ds_item_enter.dart';
import '../../../../core/widgets/ds_page_fade.dart';
import '../../../../core/widgets/ds_toast.dart';
import '../../domain/entities/public_profile_view.dart';
import '../cubit/public_profile_cubit.dart';
import '../widgets/contribution_heatmap.dart';
import '../widgets/language_breakdown.dart';
import '../widgets/profile_identity.dart';
import '../widgets/profile_stat_card.dart';
import 'github_stats_list_screen.dart';

class PublicProfileArgs {
  const PublicProfileArgs({
    required this.userId,
    this.fallbackName = 'Developer',
  });

  final String userId;
  final String fallbackName;
}

/// Read-only profile for another DevSync user (e.g. project maintainer).
///
/// Repos / GitHub stay visible. Email unlocks after an accepted connection.
class PublicProfileScreen extends StatelessWidget {
  const PublicProfileScreen({required this.args, super.key});

  final PublicProfileArgs args;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<PublicProfileCubit>()
        ..load(userId: args.userId, fallbackName: args.fallbackName),
      child: _PublicProfileView(args: args),
    );
  }
}

class _PublicProfileView extends StatelessWidget {
  const _PublicProfileView({required this.args});

  final PublicProfileArgs args;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.ds.background,
      appBar: DsAppBar(
        title: 'Maintainer',
        eyebrow: 'PROFILE',
        onNotifications: () {
          Navigator.of(context).pushNamed(AppRoutes.notifications);
        },
      ),
      body: DsPageFade(
        child: BlocBuilder<PublicProfileCubit, PublicProfileState>(
          builder: (context, state) {
            return switch (state) {
              PublicProfileInitial() || PublicProfileLoading() => const Center(
                child: CircularProgressIndicator(color: AppColors.teal),
              ),
              PublicProfileFailure(:final message) => DsEmptyState(
                icon: AppIcons.error,
                title: 'Could not load profile',
                message: message,
                actionLabel: 'Retry',
                onAction: () => context.read<PublicProfileCubit>().load(
                  userId: args.userId,
                  fallbackName: args.fallbackName,
                ),
              ),
              PublicProfileLoaded(:final view) => _PublicProfileBody(view: view),
            };
          },
        ),
      ),
    );
  }
}

class _PublicProfileBody extends StatelessWidget {
  const _PublicProfileBody({required this.view});

  final PublicProfileView view;

  VoidCallback? _openRepos(BuildContext context) {
    final profile = view.profile;
    if (!profile.hasGithub || profile.repos <= 0) return null;
    return () {
      Navigator.of(context).push(
        DsFadePageRoute<void>(
          builder: (_) => GithubStatsListScreen(
            kind: GithubStatKind.repos,
            profile: profile,
            viewingOther: true,
          ),
        ),
      );
    };
  }

  Future<void> _openGithub(BuildContext context) async {
    final username = view.profile.githubUsername.trim();
    if (username.isEmpty) return;
    final uri = Uri.parse('https://github.com/$username');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        showDsToast(
          context,
          'Could not open GitHub',
          tone: DsToastTone.error,
        );
      }
    } catch (_) {
      if (context.mounted) {
        showDsToast(
          context,
          'Could not open GitHub',
          tone: DsToastTone.error,
        );
      }
    }
  }

  Future<void> _openEmail(BuildContext context) async {
    final email = view.contactEmail?.trim() ?? '';
    if (email.isEmpty) return;
    final uri = Uri(scheme: 'mailto', path: email);
    try {
      final ok = await launchUrl(uri);
      if (!ok && context.mounted) {
        await Clipboard.setData(ClipboardData(text: email));
        if (context.mounted) {
          showDsToast(
            context,
            'Email copied',
            tone: DsToastTone.success,
          );
        }
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: email));
      if (context.mounted) {
        showDsToast(context, 'Email copied', tone: DsToastTone.success);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = view.profile;
    final textTheme = Theme.of(context).textTheme;
    final ds = context.ds;

    final sections = <Widget>[
      ProfileIdentity(
        name: profile.name,
        githubUrl: profile.githubUrl,
        completion: profile.completionScore,
      ),
      if (profile.bio.trim().isNotEmpty)
        Text(
          profile.bio,
          style: textTheme.bodyMedium?.copyWith(color: ds.textMuted),
        ),
      Row(
        children: [
          Expanded(
            child: ProfileStatCard(
              value: profile.repos,
              label: 'Repos',
              onTap: _openRepos(context),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: ProfileStatCard(value: profile.commits, label: 'Commits'),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: ProfileStatCard(
              value: profile.languageCount,
              label: 'Languages',
            ),
          ),
        ],
      ),
      ContributionHeatmap(
        activity: profile.activity,
        commits: profile.commits,
      ),
      LanguageBreakdown(languages: profile.languages, profile: profile),
      if (profile.skills.isNotEmpty)
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [for (final s in profile.skills) DsChip(label: s)],
        ),
      _ContactSection(
        view: view,
        onOpenGithub: () => _openGithub(context),
        onOpenEmail: () => _openEmail(context),
      ),
    ];

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        AppSpacing.lg,
        AppSpacing.screenPadding,
        AppSpacing.xxxl,
      ),
      itemCount: sections.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: index == sections.length - 1 ? 0 : AppSpacing.lg,
          ),
          child: DsItemEnter(index: index, child: sections[index]),
        );
      },
    );
  }
}

class _ContactSection extends StatelessWidget {
  const _ContactSection({
    required this.view,
    required this.onOpenGithub,
    required this.onOpenEmail,
  });

  final PublicProfileView view;
  final VoidCallback onOpenGithub;
  final VoidCallback onOpenEmail;

  @override
  Widget build(BuildContext context) {
    final ds = context.ds;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
        color: ds.surfaceAlt.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ds.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Text(
              'Contact',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: ds.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (view.hasGithub)
            DsInfoRow(
              icon: AppIcons.github,
              title: 'GitHub',
              subtitle: view.profile.githubUrl,
              onTap: onOpenGithub,
              trailing: Icon(
                AppIcons.forward,
                size: 18,
                color: ds.textMuted,
              ),
            ),
          if (view.isConnected && view.canContact)
            DsInfoRow(
              icon: AppIcons.mail,
              title: 'Email',
              subtitle: view.contactEmail,
              onTap: onOpenEmail,
              trailing: Icon(
                AppIcons.forward,
                size: 18,
                color: ds.textMuted,
              ),
            )
          else if (view.isConnected)
            DsInfoRow(
              icon: AppIcons.mail,
              title: 'Email',
              subtitle: 'No email on this account',
            )
          else
            DsInfoRow(
              icon: AppIcons.lock,
              title: 'Email locked',
              subtitle:
                  'Unlocks after the maintainer accepts your collaboration request',
            ),
        ],
      ),
    );
  }
}
