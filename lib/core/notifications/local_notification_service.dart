import 'dart:convert';
import 'dart:developer';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Foreground tray banners. Channel id must match AndroidManifest / MainActivity.
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  static const channelId = 'devsync_alerts';
  static const channelName = 'DevSync alerts';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _ready = false;
  void Function(String? type)? _onOpened;

  Future<void> initialize({
    required void Function(String? type) onNotificationOpened,
  }) async {
    _onOpened = onNotificationOpened;
    if (_ready) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onResponse,
    );

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelId,
        channelName,
        description: 'Collaboration requests and project updates',
        importance: Importance.high,
      ),
    );

    _ready = true;
  }

  /// Returns false when the tray banner could not be shown.
  Future<bool> show({
    required String title,
    required String body,
    String? type,
  }) async {
    if (!_ready) return false;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: 'Collaboration requests and project updates',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    try {
      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch.remainder(100000),
        title,
        body,
        details,
        payload: type == null || type.isEmpty
            ? null
            : jsonEncode({'type': type}),
      );
      return true;
    } on Object catch (error, stackTrace) {
      log(
        'Local notification show failed',
        error: error,
        stackTrace: stackTrace,
        name: 'LocalNotificationService',
      );
      return false;
    }
  }

  void _onResponse(NotificationResponse response) {
    final raw = response.payload;
    if (raw == null || raw.isEmpty) {
      _onOpened?.call(null);
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['type'] is String) {
        _onOpened?.call(decoded['type'] as String);
        return;
      }
    } on Object {
      // Ignore malformed payload.
    }
    _onOpened?.call(null);
  }
}
