import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/app_routes.dart';
import '../../../../app/devsync_app.dart';
import '../../../../core/config/app_flavor.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/notifications/fcm_service.dart';
import '../../../../core/notifications/notification_preferences.dart';
import '../../../../core/result/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/ds_app_bar.dart';
import '../../../../core/widgets/ds_button.dart';
import '../../../../core/widgets/ds_card.dart';
import '../../../../core/widgets/ds_icon.dart';
import '../../../../core/widgets/ds_info_row.dart';
import '../../../../core/widgets/ds_page_fade.dart';
import '../../../../core/widgets/ds_segmented_control.dart';
import '../../../../core/widgets/ds_staggered_entrance.dart';
import '../../../../core/widgets/ds_text_field.dart';
import '../../../../core/widgets/ds_toast.dart';
import '../../../../core/widgets/ds_toggle.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';

/// Prototype screen 21. Settings — Donia.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

enum _SessionAction { idle, signingOut, deleting }

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notifyRequests = true;
  bool _notifyMatches = true;
  bool _prefsReady = false;
  bool _enablingPush = false;
  /// Preview index; build flavor comes from [AppFlavorConfig].
  late int _flavor;
  _SessionAction _sessionAction = _SessionAction.idle;

  @override
  void initState() {
    super.initState();
    _flavor = AppFlavorConfig.isPro ? 1 : 0;
    _loadNotificationPrefs();
  }

  Future<void> _loadNotificationPrefs() async {
    if (!getIt.isRegistered<NotificationPreferencesService>()) {
      setState(() => _prefsReady = true);
      return;
    }
    final prefs = await getIt<NotificationPreferencesService>().load();
    if (!mounted) return;
    setState(() {
      _notifyRequests = prefs.requests;
      _notifyMatches = prefs.matches;
      _prefsReady = true;
    });
  }

  Future<void> _setNotifyRequests(bool value) async {
    setState(() => _notifyRequests = value);
    final service = getIt.isRegistered<NotificationPreferencesService>()
        ? getIt<NotificationPreferencesService>()
        : null;
    if (service == null) return;
    try {
      await service.setRequests(value);
    } on Object {
      if (!mounted) return;
      setState(() => _notifyRequests = !value);
      showDsToast(
        context,
        'Could not save notification setting',
        tone: DsToastTone.error,
      );
    }
  }

  Future<void> _setNotifyMatches(bool value) async {
    setState(() => _notifyMatches = value);
    final service = getIt.isRegistered<NotificationPreferencesService>()
        ? getIt<NotificationPreferencesService>()
        : null;
    if (service == null) return;
    try {
      await service.setMatches(value);
    } on Object {
      if (!mounted) return;
      setState(() => _notifyMatches = !value);
      showDsToast(
        context,
        'Could not save notification setting',
        tone: DsToastTone.error,
      );
    }
  }

  Future<void> _enablePhoneAlerts() async {
    if (_enablingPush) return;
    if (!getIt.isRegistered<FcmService>()) {
      showDsToast(
        context,
        'Push notifications are unavailable on this build',
        tone: DsToastTone.error,
      );
      return;
    }

    setState(() => _enablingPush = true);
    final result = await getIt<FcmService>().enablePushFromSettings();
    if (!mounted) return;
    setState(() => _enablingPush = false);

    switch (result) {
      case PushEnableResult.enabled:
        showDsToast(
          context,
          'Phone alerts enabled for this account',
          tone: DsToastTone.success,
        );
      case PushEnableResult.denied:
        showDsToast(
          context,
          'Allow notifications in phone Settings for DevSync',
          tone: DsToastTone.error,
        );
      case PushEnableResult.failed:
        showDsToast(
          context,
          'Could not enable phone alerts. Try again.',
          tone: DsToastTone.error,
        );
    }
  }

  int get _themeIndex => switch (DevSyncApp.themeMode) {
    ThemeMode.system => 0,
    ThemeMode.dark => 1,
    ThemeMode.light => 2,
  };

  bool get _isPro => _flavor == 1 || AppFlavorConfig.isPro;

  bool get _sessionBusy => _sessionAction != _SessionAction.idle;

  Future<void> _returnToGate() async {
    if (!mounted) return;
    Navigator.of(
      context,
      rootNavigator: true,
    ).pushNamedAndRemoveUntil(AppRoutes.intro, (route) => false);
  }

  Future<void> _showSessionBusy(_SessionAction action) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      useRootNavigator: true,
      transitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) {
        return PopScope(
          canPop: false,
          child: _SessionBusyView(deleting: action == _SessionAction.deleting),
        );
      },
    );
  }

  Future<void> _signOut() async {
    if (_sessionBusy) return;
    setState(() => _sessionAction = _SessionAction.signingOut);
    unawaited(_showSessionBusy(_SessionAction.signingOut));
    await getIt<AuthCubit>().signOut();
    await _returnToGate();
  }

  Future<void> _confirmDelete() async {
    if (_sessionBusy) return;
    final authState = getIt<AuthCubit>().state;
    final providers = authState is AuthAuthenticated
        ? authState.user.authProviders
        : const <String>[];
    final reauth = providers.contains('password')
        ? _DeleteReauth.password
        : providers.contains('google.com')
        ? _DeleteReauth.google
        : providers.contains('github.com')
        ? _DeleteReauth.github
        : _DeleteReauth.none;

    final confirmed = await showDialog<_DeleteAccountResult>(
      context: context,
      barrierColor: const Color(0x9E050F0E),
      builder: (context) => _DeleteAccountDialog(reauth: reauth),
    );
    if (confirmed == null || !mounted) return;

    setState(() => _sessionAction = _SessionAction.deleting);
    unawaited(_showSessionBusy(_SessionAction.deleting));

    final result = await getIt<AuthCubit>().deleteAccount(
      password: confirmed.password,
    );
    if (!mounted) return;

    final rootNav = Navigator.of(context, rootNavigator: true);
    if (rootNav.canPop()) rootNav.pop();
    setState(() => _sessionAction = _SessionAction.idle);

    switch (result) {
      case FailureResult(:final failure):
        showDsToast(context, failure.message, tone: DsToastTone.error);
      case Success():
        await _returnToGate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ds = context.ds;
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: !_sessionBusy,
      child: Scaffold(
        backgroundColor: context.ds.background,
        appBar: DsAppBar(
          title: 'Settings',
          eyebrow: 'WORKSPACE',
          onThemeToggle: DevSyncApp.toggleTheme,
        ),
        body: DsPageFade(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            children: [
              DsStagger(
                spacing: AppSpacing.xl,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Sec('Appearance'),
                    const SizedBox(height: AppSpacing.sm),
                    DsSegmentedControl(
                      labels: const ['System', 'Dark', 'Light'],
                      index: _themeIndex,
                      onChanged: (i) {
                        DevSyncApp.setThemeMode(switch (i) {
                          0 => ThemeMode.system,
                          1 => ThemeMode.dark,
                          _ => ThemeMode.light,
                        });
                        setState(() {});
                      },
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Sec('Notifications'),
                    const SizedBox(height: AppSpacing.sm),
                    DsCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: Column(
                        children: [
                          DsInfoRow(
                            icon: AppIcons.notifications,
                            title: 'Enable phone alerts',
                            subtitle: _enablingPush
                                ? 'Requesting permission…'
                                : 'Allow OS notifications and save this device',
                            showDivider: true,
                            onTap: _enablingPush ? null : _enablePhoneAlerts,
                          ),
                          DsInfoRow(
                            icon: AppIcons.users,
                            title: 'Requests and replies',
                            showDivider: true,
                            trailing: DsToggle(
                              value: _notifyRequests,
                              semanticLabel: 'Requests',
                              onChanged: (v) {
                                if (_prefsReady) _setNotifyRequests(v);
                              },
                            ),
                          ),
                          DsInfoRow(
                            icon: AppIcons.zap,
                            title: 'New matches',
                            trailing: DsToggle(
                              value: _notifyMatches,
                              semanticLabel: 'Matches',
                              onChanged: (v) {
                                if (_prefsReady) _setNotifyMatches(v);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Sec('App build'),
                    const SizedBox(height: AppSpacing.sm),
                    DsCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.asset(
                                  _isPro
                                      ? AppAssets.appIcon
                                      : AppAssets.appIconTeal,
                                  width: 64,
                                  height: 64,
                                  fit: BoxFit.cover,
                                  semanticLabel: _isPro
                                      ? 'DevSync Pro'
                                      : 'DevSync Free',
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _isPro ? 'DevSync Pro' : 'DevSync Free',
                                      style: textTheme.titleMedium,
                                    ),
                                    Text(
                                      _isPro
                                          ? 'Teal card, dark icon'
                                          : 'Dark card, teal icon',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: ds.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          DsSegmentedControl(
                            labels: const ['Free', 'Pro'],
                            index: _flavor,
                            onChanged: (i) => setState(() => _flavor = i),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'Build flavor: ${AppFlavorConfig.label}. '
                            'Ship with --flavor free|pro '
                            '(--dart-define=FLAVOR=pro for Pro).',
                            style: textTheme.bodySmall?.copyWith(
                              color: ds.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DsCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: Column(
                        children: [
                          DsInfoRow(
                            icon: AppIcons.chart,
                            title: 'Prompt quality',
                            subtitle: 'Relevance by version',
                            showDivider: true,
                            trailing: DsIcon(
                              AppIcons.chevronRight,
                              color: ds.textMuted,
                            ),
                            onTap: () {
                              Navigator.of(
                                context,
                              ).pushNamed(AppRoutes.promptQuality);
                            },
                          ),
                          DsInfoRow(
                            icon: AppIcons.shield,
                            title: 'Privacy',
                            subtitle: 'Public GitHub data only',
                            trailing: DsIcon(
                              AppIcons.chevronRight,
                              color: ds.textMuted,
                            ),
                            onTap: () {
                              showDsToast(
                                context,
                                'We only use public GitHub activity to suggest projects.',
                                tone: DsToastTone.info,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DsButton(
                      label: 'Sign out',
                      icon: AppIcons.signOut,
                      variant: DsButtonVariant.quiet,
                      isLoading: _sessionAction == _SessionAction.signingOut,
                      onPressed: _sessionBusy ? null : _signOut,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DsButton(
                      label: 'Delete account and data',
                      icon: AppIcons.trash,
                      variant: DsButtonVariant.danger,
                      isLoading: _sessionAction == _SessionAction.deleting,
                      onPressed: _sessionBusy ? null : _confirmDelete,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _Sec extends StatelessWidget {
  const _Sec(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: context.ds.textMuted,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
    );
  }
}

class _SessionBusyView extends StatelessWidget {
  const _SessionBusyView({required this.deleting});

  final bool deleting;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.launchGradient),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                    border: Border.all(
                      color: AppColors.teal.withValues(alpha: 0.28),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: DsIcon(
                    deleting ? AppIcons.trash : AppIcons.signOut,
                    color: AppColors.teal,
                    size: 28,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxxl),
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: AppColors.teal,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  deleting ? 'Deleting your account' : 'Signing you out',
                  textAlign: TextAlign.center,
                  style: textTheme.headlineSmall?.copyWith(
                    color: AppColors.mint,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  deleting
                      ? 'Removing your profile and ending this session. This can take a few seconds.'
                      : 'Clearing your session. Almost done.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.mint.withValues(alpha: 0.72),
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _DeleteReauth { password, google, github, none }

class _DeleteAccountResult {
  const _DeleteAccountResult({this.password});

  final String? password;
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.reauth});

  final _DeleteReauth reauth;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _confirm = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _confirm.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _needsPassword => widget.reauth == _DeleteReauth.password;

  bool get _canDelete {
    if (_confirm.text.trim().toUpperCase() != 'DELETE') return false;
    if (_needsPassword && _password.text.isEmpty) return false;
    return true;
  }

  String get _body {
    const base =
        'This permanently deletes your profile, projects, join requests, '
        'and match feedback. It can’t be undone.';
    return switch (widget.reauth) {
      _DeleteReauth.google =>
        '$base\n\nNext, Google will ask you to confirm it’s you.',
      _DeleteReauth.github =>
        '$base\n\nNext, GitHub will ask you to confirm it’s you.',
      _DeleteReauth.password =>
        '$base\n\nEnter your password to confirm.',
      _DeleteReauth.none => base,
    };
  }

  String get _ctaLabel => switch (widget.reauth) {
    _DeleteReauth.google => 'Continue with Google',
    _DeleteReauth.github => 'Continue with GitHub',
    _ => 'Delete account',
  };

  void _submit() {
    if (!_canDelete || _submitting) return;
    setState(() => _submitting = true);
    Navigator.of(context).pop(
      _DeleteAccountResult(
        password: _needsPassword ? _password.text : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ds = context.ds;
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: !_submitting,
      child: Dialog(
        backgroundColor: ds.background,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMatch),
          side: BorderSide(color: ds.border),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: ds.danger,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                ),
                alignment: Alignment.center,
                child: DsIcon(AppIcons.trash, color: AppColors.forest),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Delete your account?',
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                _body,
                style: textTheme.bodyMedium?.copyWith(color: ds.textMuted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_needsPassword) ...[
                DsTextField(
                  label: 'Password',
                  controller: _password,
                  obscureText: true,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              DsTextField(
                label: 'Type DELETE to confirm',
                controller: _confirm,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.lg),
              DsButton(
                label: _ctaLabel,
                variant: DsButtonVariant.dangerFilled,
                isLoading: _submitting,
                onPressed: _canDelete && !_submitting ? _submit : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              DsButton(
                label: 'Keep my account',
                variant: DsButtonVariant.quiet,
                onPressed: _submitting
                    ? null
                    : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
