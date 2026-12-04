import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/app_routes.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/navigation/open_host_drawer.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/ds_app_bar.dart';
import '../../../../core/widgets/ds_empty_state.dart';
import '../../../../core/widgets/ds_fade_switch.dart';
import '../../../../core/widgets/ds_icon_button.dart';
import '../../../../core/widgets/ds_tab_switcher.dart';
import '../../../../core/widgets/ds_toast.dart';
import '../../../shell/presentation/widgets/inbox_badge_builder.dart';
import '../../domain/entities/project.dart';
import '../cubit/projects_cubit.dart';
import '../widgets/devsync_bottom_nav.dart';
import '../widgets/project_background.dart';
import 'add_or_edit_project_screen.dart';
import 'discover_projects_screen.dart';
import 'my_projects_screen.dart';
import 'project_details_screen.dart';

class ProjectsShell extends StatelessWidget {
  const ProjectsShell({
    super.key,
    this.showBottomNav = true,
    this.initialTab = 0,
    this.onMenuPressed,
  });

  /// When embedded in [HomeShellScreen], hide the feature-local bottom nav.
  final bool showBottomNav;

  /// 0 = Discover, 1 = My projects. Driven by home bottom nav when embedded.
  final int initialTab;

  /// Opens the host [AppDrawer]. When null, falls back to [openHostDrawer]
  /// then a local bottom sheet (standalone `/projects` route).
  final VoidCallback? onMenuPressed;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<ProjectsCubit>()..load(),
      child: _ProjectsShellView(
        showBottomNav: showBottomNav,
        initialTab: initialTab,
        onMenuPressed: onMenuPressed,
      ),
    );
  }
}

class _ProjectsShellView extends StatefulWidget {
  const _ProjectsShellView({
    required this.showBottomNav,
    required this.initialTab,
    this.onMenuPressed,
  });

  final bool showBottomNav;
  final int initialTab;
  final VoidCallback? onMenuPressed;

  @override
  State<_ProjectsShellView> createState() => _ProjectsShellViewState();
}

class _ProjectsShellViewState extends State<_ProjectsShellView> {
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
    _selectedIndex = _clampTab(widget.initialTab);
  }

  @override
  void didUpdateWidget(covariant _ProjectsShellView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      final next = _clampTab(widget.initialTab);
      if (next != _selectedIndex) {
        setState(() => _selectedIndex = next);
      }
    }
  }

  /// When embedded, only Discover / My projects are valid.
  int _clampTab(int tab) {
    if (!widget.showBottomNav) {
      return tab == 1 ? 1 : 0;
    }
    return tab.clamp(0, 3);
  }

  String get _title {
    switch (_selectedIndex) {
      case 0:
        return 'Discover';
      case 1:
        return 'My projects';
      case 2:
        return 'Inbox';
      default:
        return 'Profile';
    }
  }

  void _openProject(Project project) {
    final cubit = context.read<ProjectsCubit>();
    Navigator.of(context)
        .push<void>(
          DsFadePageRoute<void>(
            builder: (_) => ProjectDetailsScreen(project: project),
          ),
        )
        .then((_) {
          if (!mounted) return;
          cubit.refresh();
        });
  }

  Future<void> _openEditor([Project? initialProject]) async {
    final wasEditing = initialProject != null;
    final cubit = context.read<ProjectsCubit>();
    final saved = await Navigator.of(context).push<bool>(
      DsFadePageRoute<bool>(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: AddOrEditProjectScreen(initialProject: initialProject),
        ),
      ),
    );

    if (!mounted || saved != true) {
      return;
    }

    if (!wasEditing) {
      setState(() => _selectedIndex = 1);
    }
  }

  void _showToast(String message) {
    final isDelete = message.toLowerCase().contains('deleted');
    showDsToast(
      context,
      message,
      tone: isDelete ? DsToastTone.error : DsToastTone.success,
      icon: isDelete ? AppIcons.trash : null,
    );
  }

  void _showMenu() {
    if (widget.onMenuPressed != null) {
      widget.onMenuPressed!();
      return;
    }
    if (openHostDrawer(context)) return;
    _showStandaloneMenuSheet();
  }

  /// Fallback when [ProjectsShell] is opened outside the home shell.
  void _showStandaloneMenuSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: context.ds.surfaceAlt,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: context.ds.border),
                        ),
                        child: const Icon(
                          AppIcons.code,
                          color: AppColors.teal,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DEVSYNC',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: AppColors.teal),
                          ),
                          Text(
                            'Build in the open.',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _MenuTile(
                  icon: AppIcons.sparkle,
                  label: 'Discover projects',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    setState(() => _selectedIndex = 0);
                  },
                ),
                _MenuTile(
                  icon: AppIcons.projects,
                  label: 'My projects',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    setState(() => _selectedIndex = 1);
                  },
                ),
                _MenuTile(
                  icon: AppIcons.plus,
                  label: 'List a project',
                  accent: true,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openEditor();
                  },
                ),
                const Divider(height: 22),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'An atmospheric workspace for open-source builders.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.ds.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.ds.background,
      extendBody: true,
      resizeToAvoidBottomInset: widget.showBottomNav,
      body: ProjectBackground(
        child: Column(
          children: [
            InboxBadgeBuilder(
              builder: (context, hasUnreadNotifications, _) {
                return DsAppBar(
                  // Brand eyebrow stays global. Page titles for Discover /
                  // My projects live in the body (DsPageHeader.page).
                  title: _selectedIndex <= 1 ? '' : _title,
                  eyebrow: 'DEVSYNC',
                  showMenu: true,
                  onMenu: _showMenu,
                  actions: [
                    DsIconButton(
                      icon: AppIcons.notifications,
                      tooltip: 'Notifications',
                      showBadge: hasUnreadNotifications,
                      onPressed: () {
                        Navigator.of(
                          context,
                        ).pushNamed(AppRoutes.notifications);
                      },
                    ),
                    DsIconButton(
                      icon: AppIcons.externalLink,
                      tooltip: 'List a project',
                      active: true,
                      onPressed: _openEditor,
                    ),
                  ],
                );
              },
            ),
            Expanded(
              child: BlocListener<ProjectsCubit, ProjectsState>(
                listenWhen: (previous, current) =>
                    current is ProjectOperationSuccess &&
                    (previous is! ProjectOperationSuccess ||
                        previous.operationId != current.operationId),
                listener: (context, state) {
                  if (state is ProjectOperationSuccess) {
                    _showToast(state.message);
                  }
                },
                child: BlocBuilder<ProjectsCubit, ProjectsState>(
                  builder: (context, state) {
                    return switch (state) {
                      ProjectsInitial() || ProjectsLoading() => const Center(
                        child: CircularProgressIndicator(),
                      ),
                      ProjectsFailure(:final message) => DsEmptyState(
                        icon: AppIcons.projects,
                        title: 'Could not load projects',
                        message: message,
                        actionLabel: 'Retry',
                        onAction: () => context.read<ProjectsCubit>().load(),
                      ),
                      ProjectsLoaded() => DsTabSwitcher(
                        index: widget.showBottomNav
                            ? _selectedIndex.clamp(0, 3)
                            : _selectedIndex.clamp(0, 1),
                        children: [
                          DiscoverProjectsScreen(onOpenProject: _openProject),
                          MyProjectsScreen(
                            onOpenProject: _openProject,
                            onEditProject: (project) => _openEditor(project),
                            onCreateProject: _openEditor,
                          ),
                          if (widget.showBottomNav) ...[
                            const _PlaceholderTab(
                              icon: AppIcons.inbox,
                              eyebrow: 'WORKSPACE',
                              title: 'Your inbox is clear',
                              description:
                                  'Collaboration requests and project invites '
                                  'will appear here.',
                            ),
                            const _PlaceholderTab(
                              icon: AppIcons.profile,
                              eyebrow: 'DEVELOPER PROFILE',
                              title: 'Build your signal',
                              description:
                                  'Showcase your skills, contributions and the '
                                  'projects you care about.',
                            ),
                          ],
                        ],
                      ),
                    };
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: widget.showBottomNav
          ? DevSyncBottomNav(
              selectedIndex: _selectedIndex,
              onSelected: (index) => setState(() => _selectedIndex = index),
            )
          : null,
      floatingActionButton: _selectedIndex == 1
          ? FloatingActionButton(
              onPressed: _openEditor,
              tooltip: 'Add a new project',
              child: const Icon(AppIcons.plus),
            )
          : null,
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(
            children: [
              Icon(
                icon,
                size: 19,
                color: accent ? AppColors.teal : context.ds.textMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: accent ? AppColors.teal : context.ds.textPrimary,
                  ),
                ),
              ),
              Icon(
                AppIcons.chevronRight,
                size: 18,
                color: accent
                    ? AppColors.teal
                    : context.ds.textMuted.withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaceholderTab extends StatelessWidget {
  const _PlaceholderTab({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: context.ds.surface.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: context.ds.border),
                ),
                child: Icon(icon, size: 30, color: AppColors.teal),
              ),
              const SizedBox(height: 20),
              Text(
                eyebrow,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: AppColors.teal),
              ),
              const SizedBox(height: 5),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 8),
              Text(
                description,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.ds.textMuted,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 46),
            ],
          ),
        ),
      ),
    );
  }
}
