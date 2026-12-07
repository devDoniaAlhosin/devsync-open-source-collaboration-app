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
import '../widgets/project_background.dart';
import 'add_or_edit_project_screen.dart';
import 'discover_projects_screen.dart';
import 'my_projects_screen.dart';
import 'project_details_screen.dart';

/// Discover + My projects pane embedded in [HomeShellScreen].
///
/// Does not own bottom navigation — that belongs to the home shell only.
class ProjectsShell extends StatelessWidget {
  const ProjectsShell({super.key, this.initialTab = 0, this.onMenuPressed});

  /// 0 = Discover, 1 = My projects.
  final int initialTab;

  /// Opens the host [AppDrawer].
  final VoidCallback? onMenuPressed;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<ProjectsCubit>()..load(),
      child: _ProjectsShellView(
        initialTab: initialTab,
        onMenuPressed: onMenuPressed,
      ),
    );
  }
}

class _ProjectsShellView extends StatefulWidget {
  const _ProjectsShellView({required this.initialTab, this.onMenuPressed});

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

  int _clampTab(int tab) => tab == 1 ? 1 : 0;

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

    if (!mounted || saved != true) return;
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
    openHostDrawer(context);
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      backgroundColor: context.ds.background,
      extendBody: true,
      // Keep the project list full-height while searching; keyboard overlays.
      resizeToAvoidBottomInset: false,
      body: ProjectBackground(
        child: Column(
          children: [
            InboxBadgeBuilder(
              builder: (context, hasUnreadNotifications, _) {
                final isMine = _selectedIndex == 1;
                return DsAppBar(
                  title: isMine ? 'Projects' : 'Discover',
                  eyebrow: isMine ? 'YOURS' : 'EXPLORE',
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
                        index: _selectedIndex.clamp(0, 1),
                        children: [
                          DiscoverProjectsScreen(onOpenProject: _openProject),
                          MyProjectsScreen(
                            onOpenProject: _openProject,
                            onEditProject: (project) => _openEditor(project),
                            onCreateProject: _openEditor,
                          ),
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
      floatingActionButton: _selectedIndex == 1 && !keyboardOpen
          ? FloatingActionButton(
              onPressed: _openEditor,
              tooltip: 'Add a new project',
              child: const Icon(AppIcons.plus),
            )
          : null,
    );
  }
}
