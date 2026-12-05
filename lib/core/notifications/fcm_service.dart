import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/notifications/data/datasources/notifications_remote_data_source.dart';
import '../../features/notifications/data/datasources/notify_remote_data_source.dart';
import '../../firebase_options.dart';
import '../constants/firestore_collections.dart';
import 'local_notification_service.dart';
import 'notification_preferences.dart';

/// Result of an explicit Settings → Enable phone alerts attempt.
enum PushEnableResult { enabled, denied, failed }

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  log('Background message: ${message.messageId}');
}

class FcmService {
  FcmService({
    required this.auth,
    required this.firestore,
    required this.onForegroundMessage,
    required this.onNotificationOpened,
    this.preferences,
    this.notifyRemote,
    this.notificationsRemote,
    LocalNotificationService? localNotifications,
  }) : _localNotifications =
           localNotifications ?? LocalNotificationService.instance;

  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final void Function(String title, String body) onForegroundMessage;
  /// [type] is the FCM data `type` (e.g. request_accepted, project_updated).
  final void Function(String? type) onNotificationOpened;
  final NotificationPreferencesService? preferences;
  final NotifyRemoteDataSource? notifyRemote;
  final NotificationsRemoteDataSource? notificationsRemote;
  final LocalNotificationService _localNotifications;

  String? _lastUid;
  String? _lastToken;

  static String? typeOf(RemoteMessage message) {
    final type = message.data['type'];
    return type is String && type.isNotEmpty ? type : null;
  }

  Future<void> initialize() async {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    await _localNotifications.initialize(
      onNotificationOpened: onNotificationOpened,
    );

    final messaging = FirebaseMessaging.instance;

    FirebaseMessaging.onMessage.listen((message) async {
      final type = message.data['type'];
      final prefs = preferences?.loadLocal() ?? const NotificationPreferences();
      if (type is String && type.isNotEmpty && !prefs.allowsType(type)) {
        return;
      }

      final notification = message.notification;
      final dataTitle = message.data['title'];
      final dataBody = message.data['body'];
      final title =
          notification?.title ??
          (dataTitle is String ? dataTitle : 'New request');
      final body = notification?.body ?? (dataBody is String ? dataBody : '');

      // Tray banner while app is open; toast only if local show fails.
      final shown = await _localNotifications.show(
        title: title,
        body: body,
        type: type is String ? type : null,
      );
      if (!shown) {
        onForegroundMessage(title, body);
      }
    });

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      onNotificationOpened(typeOf(message));
    });

    final initialMessage = await messaging.getInitialMessage();
    if (initialMessage != null) {
      onNotificationOpened(typeOf(initialMessage));
    }

    // Persist every registration / refresh so /notify can multicast.
    messaging.onRegistered.listen(_saveToken);

    await _registerIfAuthorized(messaging);

    auth.authStateChanges().listen((user) async {
      if (user == null) {
        // Backup if prepareForSignOut was skipped; prefer unregister before signOut.
        await _removeSavedTokenLocalOnly();
        return;
      }
      await _registerIfAuthorized(messaging);
      // Keep foreground prefs aligned with the signed-in account.
      await preferences?.load();
      // Same-device QA: surface inbox alerts that arrived while another account
      // held this phone's FCM token.
      await _alertLatestUnread();
    });
  }

  Future<void> _alertLatestUnread() async {
    final remote = notificationsRemote;
    if (remote == null) return;
    try {
      final unread = await remote.fetchLatestUnread();
      if (unread == null) return;
      final prefs = preferences?.loadLocal() ?? const NotificationPreferences();
      if (!prefs.allowsType(unread.type)) return;
      await _localNotifications.show(
        title: unread.title,
        body: unread.body,
        type: unread.type,
      );
    } on Object catch (error, stackTrace) {
      log(
        'Could not surface unread inbox alert',
        error: error,
        stackTrace: stackTrace,
        name: 'FcmService',
      );
    }
  }

  /// Call while still signed in, before FirebaseAuth.signOut().
  Future<void> prepareForSignOut() async {
    var token = _lastToken;
    if (token == null || token.isEmpty) {
      try {
        // ignore: deprecated_member_use
        token = await FirebaseMessaging.instance.getToken();
      } on Object {
        token = null;
      }
    }
    final trimmed = token?.trim() ?? '';
    final uid = auth.currentUser?.uid ?? _lastUid;

    if (trimmed.isNotEmpty) {
      final remote = notifyRemote;
      if (remote != null && auth.currentUser != null) {
        try {
          await remote.unregisterFcmToken(token: trimmed);
        } on Object catch (error, stackTrace) {
          log(
            'FCM unregister failed',
            error: error,
            stackTrace: stackTrace,
            name: 'FcmService',
          );
        }
      }
    }

    if (uid != null && trimmed.isNotEmpty) {
      try {
        await firestore
            .collection(FirestoreCollections.users)
            .doc(uid)
            .collection(FirestoreCollections.fcmTokens)
            .doc(trimmed)
            .delete();
      } on Object catch (error, stackTrace) {
        log(
          'Could not remove FCM token before sign-out',
          error: error,
          stackTrace: stackTrace,
          name: 'FcmService',
        );
      }
    }

    _lastUid = null;
    _lastToken = null;
  }

  Future<AuthorizationStatus> requestPermission() async {
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (_isAuthorized(settings.authorizationStatus)) {
      await _registerAndPersist(messaging);
    }

    return settings.authorizationStatus;
  }

  /// Re-save token after login when OS permission is already granted.
  Future<void> ensureRegisteredForCurrentUser() async {
    await _registerIfAuthorized(FirebaseMessaging.instance);
  }

  /// Whether the OS already allows notification alerts for this app.
  Future<bool> isPushAuthorized() async {
    final settings =
        await FirebaseMessaging.instance.getNotificationSettings();
    return _isAuthorized(settings.authorizationStatus);
  }

  static const _osPromptedKey = 'fcm_os_permission_prompted';

  /// Registers the token when allowed. Prompts the OS once so maintainers
  /// (who never hit the post-request permission screen) still get pushes.
  Future<void> ensurePushReady() async {
    final messaging = FirebaseMessaging.instance;
    var settings = await messaging.getNotificationSettings();
    if (_isAuthorized(settings.authorizationStatus)) {
      await _registerAndPersist(messaging);
      return;
    }

    // Already prompted once this install — do not nag.
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_osPromptedKey) == true) {
      // User may have enabled notifications later in system Settings.
      settings = await messaging.getNotificationSettings();
      if (_isAuthorized(settings.authorizationStatus)) {
        await _registerAndPersist(messaging);
        return;
      }
      log(
        'FCM: permission not granted; token not saved '
        '(status=${settings.authorizationStatus}). '
        'Enable notifications in phone Settings for DevSync.',
        name: 'FcmService',
      );
      return;
    }

    await prefs.setBool(_osPromptedKey, true);
    final status = await requestPermission();
    if (!_isAuthorized(status)) {
      log(
        'FCM: user declined notifications; other devices will not get pushes '
        'for this account until Allow is granted in Settings',
        name: 'FcmService',
      );
    }
  }

  /// Settings self-heal: re-prompt OS and persist token for this account.
  Future<PushEnableResult> enablePushFromSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_osPromptedKey);

      final status = await requestPermission();
      await prefs.setBool(_osPromptedKey, true);

      if (!_isAuthorized(status)) {
        return PushEnableResult.denied;
      }
      return PushEnableResult.enabled;
    } on Object catch (error, stackTrace) {
      log(
        'FCM enablePushFromSettings failed',
        error: error,
        stackTrace: stackTrace,
        name: 'FcmService',
      );
      return PushEnableResult.failed;
    }
  }

  Future<void> _registerIfAuthorized(FirebaseMessaging messaging) async {
    final settings = await messaging.getNotificationSettings();
    if (_isAuthorized(settings.authorizationStatus)) {
      await _registerAndPersist(messaging);
    }
  }

  Future<void> _registerAndPersist(FirebaseMessaging messaging) async {
    try {
      await messaging.register();
    } on Object catch (error, stackTrace) {
      log(
        'FCM register failed',
        error: error,
        stackTrace: stackTrace,
        name: 'FcmService',
      );
    }

    // Fallback when onRegistered already fired before the listener attached.
    try {
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveToken(token);
      }
    } on Object catch (error, stackTrace) {
      log(
        'FCM getToken failed',
        error: error,
        stackTrace: stackTrace,
        name: 'FcmService',
      );
    }
  }

  bool _isAuthorized(AuthorizationStatus status) =>
      status == AuthorizationStatus.authorized ||
      status == AuthorizationStatus.provisional;

  Future<void> _saveToken(String token) async {
    final user = auth.currentUser;
    if (user == null) return;
    final trimmed = token.trim();
    if (trimmed.isEmpty) return;

    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'ios',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.android => 'android',
      _ => defaultTargetPlatform.name,
    };

    try {
      await firestore
          .collection(FirestoreCollections.users)
          .doc(user.uid)
          .collection(FirestoreCollections.fcmTokens)
          .doc(trimmed)
          .set({
            'token': trimmed,
            'platform': platform,
            'updatedAt': FieldValue.serverTimestamp(),
          });
      _lastUid = user.uid;
      _lastToken = trimmed;
      log(
        'FCM token saved for ${user.uid} ($platform)',
        name: 'FcmService',
      );

      // Admin claim: detach this device from any other account.
      final remote = notifyRemote;
      if (remote != null) {
        await remote.registerFcmToken(token: trimmed, platform: platform);
      }
    } on Object catch (error, stackTrace) {
      log(
        'Could not save FCM token',
        error: error,
        stackTrace: stackTrace,
        name: 'FcmService',
      );
    }
  }

  Future<void> _removeSavedTokenLocalOnly() async {
    final uid = _lastUid;
    final token = _lastToken;
    _lastUid = null;
    _lastToken = null;
    if (uid == null || token == null || token.isEmpty) return;

    try {
      await firestore
          .collection(FirestoreCollections.users)
          .doc(uid)
          .collection(FirestoreCollections.fcmTokens)
          .doc(token)
          .delete();
      log('FCM token removed locally for $uid', name: 'FcmService');
    } on Object catch (error, stackTrace) {
      log(
        'Could not remove FCM token',
        error: error,
        stackTrace: stackTrace,
        name: 'FcmService',
      );
    }
  }
}
