import 'package:devsync_open_source_collaboration_app/features/profile/presentation/screens/connect_github_entry.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/presentation/screens/edit_profile_entry.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/presentation/screens/insights_screen.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/presentation/screens/public_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/di/injection.dart';
import '../core/theme/app_animations.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/ds_fade_switch.dart';
import '../core/widgets/ds_splash.dart';
import '../core/widgets/ds_toast.dart';
import '../features/auth/presentation/cubit/auth_cubit.dart';
import '../features/auth/presentation/screens/choose_path_screen.dart';
import '../features/auth/presentation/screens/code_sign_in_screen.dart';
import '../features/auth/presentation/screens/forgot_password_screen.dart';
import '../features/auth/presentation/screens/login_screen.dart';
import '../features/auth/presentation/screens/register_screen.dart';
import '../features/auth/presentation/screens/verify_code_screen.dart';
import '../features/auth/presentation/screens/verify_email_screen.dart';
import '../features/auth/presentation/screens/welcome_screen.dart';
import '../features/auth/presentation/widgets/auth_gate.dart';
import '../features/matching/presentation/screens/ai_analytics_screen.dart';
import '../features/matching/presentation/screens/ai_matching_studio_screen.dart';
import '../features/matching/presentation/screens/liked_matches_screen.dart';
import '../features/matching/presentation/screens/prompt_quality_screen.dart';
import '../features/matching/presentation/cubit/matching_cubit.dart';
import '../features/matching/presentation/screens/project_details_screen.dart'
    as match_details;
import '../features/notifications/presentation/screens/notifications_screen.dart';
import '../features/projects/domain/entities/project.dart';
import '../features/projects/presentation/screens/project_details_screen.dart';
import '../features/requests/presentation/screens/connected_celebration_screen.dart';
import '../features/requests/presentation/screens/notification_permission_screen.dart';
import '../features/shell/presentation/screens/home_shell_screen.dart';
import '../features/shell/presentation/screens/settings_screen.dart';
import '../features/shell/presentation/screens/stub_screen.dart';
import 'app_routes.dart';

/// Root app — **light theme is the default**.
class DevSyncApp extends StatefulWidget {
  const DevSyncApp({super.key, this.showSplash = true});

  /// Set `false` in widget tests to skip the open animation.
  final bool showSplash;

  static final _navigatorKey = GlobalKey<NavigatorState>();
  static final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  static String? _pendingNotificationType;
  static bool _pendingNotificationNavigation = false;

  static _DevSyncAppState? _state;

  static ThemeMode get themeMode => _state?._themeMode ?? ThemeMode.light;

  /// Home shell tab for an FCM / inbox event type.
  static int tabForNotificationType(String? type) {
    if (type == null || type.isEmpty) return 3;
    if (type == 'project_updated') return 1; // Discover
    if (type == 'new_match' || type.startsWith('match_')) return 0; // Matches
    // request_received / accepted / declined → Requests
    return 3;
  }

  static void openFromNotification([String? type]) {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) {
      _pendingNotificationNavigation = true;
      _pendingNotificationType = type;
      return;
    }

    _pendingNotificationNavigation = false;
    _pendingNotificationType = null;
    navigator.pushNamedAndRemoveUntil(
      AppRoutes.home,
      (route) => false,
      arguments: tabForNotificationType(type),
    );
  }

  /// Opens the Requests tab (inbox taps / legacy callers).
  static void openRequests() => openFromNotification('request_received');

  static void showNotification(String title, String body) {
    final context = _navigatorKey.currentContext;
    if (context == null) return;

    showDsToast(
      context,
      body.isEmpty ? title : '$title\n$body',
      tone: DsToastTone.info,
    );
  }

  /// Toggle light / dark from the app bar.
  static void toggleTheme() => _state?._toggleTheme();

  static void setThemeMode(ThemeMode mode) => _state?._setThemeMode(mode);

  @override
  State<DevSyncApp> createState() => _DevSyncAppState();
}

class _DevSyncAppState extends State<DevSyncApp> {
  ThemeMode _themeMode = ThemeMode.light;
  late bool _booting;
  late bool _appVisible;

  @override
  void initState() {
    super.initState();
    DevSyncApp._state = this;
    _booting = widget.showSplash;
    _appVisible = !widget.showSplash;
    _syncSystemUi(_themeMode);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (DevSyncApp._pendingNotificationNavigation) {
        DevSyncApp.openFromNotification(DevSyncApp._pendingNotificationType);
      }
    });
  }

  @override
  void dispose() {
    if (DevSyncApp._state == this) DevSyncApp._state = null;
    super.dispose();
  }

  void _toggleTheme() {
    _setThemeMode(
      _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light,
    );
  }

  void _setThemeMode(ThemeMode mode) {
    setState(() {
      _themeMode = mode;
      _syncSystemUi(mode);
    });
  }

  void _syncSystemUi(ThemeMode mode) {
    final platformDark =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
        Brightness.dark;
    final dark =
        mode == ThemeMode.dark || (mode == ThemeMode.system && platformDark);
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: dark
            ? AppColors.darkBackground
            : AppColors.lightBackground,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: 'DevSync',
      debugShowCheckedModeBanner: false,
      navigatorKey: DevSyncApp._navigatorKey,
      scaffoldMessengerKey: DevSyncApp._scaffoldMessengerKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      builder: (context, child) {
        final content = child ?? const SizedBox.shrink();
        if (!widget.showSplash) return content;
        if (!_booting) return content;

        return Stack(
          fit: StackFit.expand,
          children: [
            if (_appVisible) _LaunchReveal(child: content),
            DsSplash(
              onReveal: () {
                if (!mounted) return;
                setState(() => _appVisible = true);
                _syncSystemUi(_themeMode);
              },
              onFinished: () {
                if (!mounted) return;
                setState(() => _booting = false);
              },
            ),
          ],
        );
      },
      initialRoute: AppRoutes.intro,
      onGenerateRoute: _onGenerateRoute,
    );

    if (!getIt.isRegistered<AuthCubit>()) return app;

    return BlocProvider.value(value: getIt<AuthCubit>(), child: app);
  }

  /// Named pushes use [DsFadePageRoute] (proto `motion-enter` feel).
  static Route<dynamic>? _onGenerateRoute(RouteSettings settings) {
    final name = settings.name;
    if (name == null) return null;

    final Widget? page = switch (name) {
      AppRoutes.intro => const AuthGate(),
      AppRoutes.welcome => const WelcomeScreen(),
      AppRoutes.login => const LoginScreen(),
      AppRoutes.register => const RegisterScreen(),
      AppRoutes.forgotPassword => const ForgotPasswordScreen(),
      AppRoutes.codeSignIn => const CodeSignInScreen(),
      AppRoutes.verifyCode => const VerifyCodeScreen(),
      AppRoutes.verifyEmail => VerifyEmailScreen(
        email: _emailArg(settings.arguments),
      ),
      AppRoutes.choosePath => const ChoosePathScreen(),
      AppRoutes.settings => const SettingsScreen(),
      AppRoutes.home => HomeShellScreen(
        initialIndex: settings.arguments is int
            ? settings.arguments! as int
            : 0,
      ),
      AppRoutes.feed => const HomeShellScreen(initialIndex: 0),
      AppRoutes.likedMatches => const LikedMatchesScreen(),
      AppRoutes.editProfile => EditProfileEntry.fromArgs(settings.arguments),
      AppRoutes.analytics => const AiAnalyticsScreen(),
      AppRoutes.aiStudio => _aiStudioPage(settings.arguments),
      // Host in HomeShell so drawer + real bottom nav stay available.
      AppRoutes.projects => const HomeShellScreen(initialIndex: 2),
      AppRoutes.projectDetail => _projectDetailPage(settings.arguments),
      AppRoutes.profile => const HomeShellScreen(initialIndex: 4),
      AppRoutes.publicProfile => _publicProfilePage(settings.arguments),
      AppRoutes.connectGithub => ConnectGithubEntry.fromArgs(
        settings.arguments,
      ),
      AppRoutes.requests => const HomeShellScreen(initialIndex: 3),
      AppRoutes.notificationPermission => NotificationPermissionScreen(
        args: settings.arguments is NotificationPermissionArgs
            ? settings.arguments! as NotificationPermissionArgs
            : const NotificationPermissionArgs(
                maintainerName: 'Karim',
                projectName: 'flutter-oss/charts',
              ),
      ),
      AppRoutes.connected => ConnectedCelebrationScreen(
        args: settings.arguments is ConnectedCelebrationArgs
            ? settings.arguments! as ConnectedCelebrationArgs
            : const ConnectedCelebrationArgs(
                collaboratorName: 'Sara',
                collaboratorInitials: 'SA',
                projectName: 'devsync-api',
              ),
      ),
      AppRoutes.discover => const HomeShellScreen(initialIndex: 1),
      // Out of delivery scope — land on home Matches.
      AppRoutes.tasks => const HomeShellScreen(),
      AppRoutes.aiInsights => const AiAnalyticsScreen(),
      AppRoutes.insights => const InsightsScreen(),
      AppRoutes.promptQuality => const PromptQualityScreen(),
      AppRoutes.community => const HomeShellScreen(),
      AppRoutes.notifications => const NotificationsScreen(),
      _ => null,
    };

    if (page == null) return null;
    return DsFadePageRoute<dynamic>(settings: settings, builder: (_) => page);
  }

  static String? _emailArg(Object? args) {
    return args is Map ? args['email'] as String? : null;
  }

  static Widget _aiStudioPage(Object? args) {
    if (args is MatchingCubit) {
      return AiMatchingStudioScreen(cubit: args);
    }
    return const AiMatchingStudioScreen();
  }

  static Widget _projectDetailPage(Object? args) {
    if (args is match_details.MatchProjectDetailsArguments) {
      return match_details.MatchProjectDetailsScreen(arguments: args);
    }
    if (args is Project) {
      return ProjectDetailsScreen(project: args);
    }
    return const StubScreen(
      title: 'Project detail',
      owner: 'Bishay',
      description: 'Open a project from Discover, Matches, or My projects.',
    );
  }

  static Widget _publicProfilePage(Object? args) {
    if (args is PublicProfileArgs) {
      return PublicProfileScreen(args: args);
    }
    return const StubScreen(
      title: 'Profile',
      owner: 'Saga',
      description: 'Open a maintainer from project details to view their profile.',
    );
  }
}

/// First-page content rises in while the splash mark is still centered.
class _LaunchReveal extends StatefulWidget {
  const _LaunchReveal({required this.child});

  final Widget child;

  @override
  State<_LaunchReveal> createState() => _LaunchRevealState();
}

class _LaunchRevealState extends State<_LaunchReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppAnimations.handoff,
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = CurvedAnimation(
      parent: _controller,
      curve: AppAnimations.emphasized,
    );
    return FadeTransition(
      opacity: motion,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(motion),
        child: widget.child,
      ),
    );
  }
}
