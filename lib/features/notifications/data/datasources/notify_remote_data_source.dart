import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../../auth/data/datasources/auth_email_api.dart';

/// Calls Vercel Admin `POST /notify` after request / project events.
class NotifyRemoteDataSource {
  NotifyRemoteDataSource({
    FirebaseAuth? auth,
    HttpClient? client,
    String? baseUrl,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _client = client ?? HttpClient(),
       _baseUrl = baseUrl ?? AuthEmailApi.defaultAuthApiBase();

  final FirebaseAuth _auth;
  final HttpClient _client;
  final String _baseUrl;

  /// Best-effort: logs failures; does not throw to fire-and-forget callers.
  Future<void> notifyRequestEvent({
    required String requestId,
    required String event,
  }) {
    return _postNotify({
      'requestId': requestId,
      'event': event,
    });
  }

  /// Owner updated a project — alert accepted collaborators.
  Future<void> notifyProjectUpdated({required String projectId}) {
    return _postNotify({
      'projectId': projectId,
      'event': 'project_updated',
    });
  }

  /// Bind this device token to the signed-in user; releases it from any other uid.
  Future<void> registerFcmToken({
    required String token,
    required String platform,
  }) {
    return _postJson('/fcm/register', {
      'token': token,
      'platform': platform,
    });
  }

  /// Release this device token before sign-out (clears fcmTokenIndex).
  Future<void> unregisterFcmToken({required String token}) {
    return _postJson('/fcm/unregister', {'token': token});
  }

  Future<void> _postNotify(Map<String, String> body) async {
    return _postJson('/notify', body);
  }

  Future<void> _postJson(String path, Map<String, String> body) async {
    final user = _auth.currentUser;
    if (user == null) {
      _log('skip: no signed-in user event=${body['event']}');
      return;
    }

    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      _log('skip: empty id token event=${body['event']}');
      return;
    }

    final base = _baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base$path');

    try {
      final request = await _client.postUrl(uri);
      request.headers
        ..contentType = ContentType.json
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.write(jsonEncode(body));
      final response = await request.close();
      final responseBody = await response.transform(utf8.decoder).join();
      final code = response.statusCode;

      if (code < 200 || code >= 300) {
        log(
          'POST $path failed: $code $responseBody body=$body',
          name: 'NotifyRemoteDataSource',
        );
        return;
      }

      _log('ok $path: $code $responseBody');
      if (kDebugMode &&
          path == '/notify' &&
          responseBody.contains('"sent":0')) {
        _log(
          'FCM sent=0 — recipient likely missing fcmTokens or disabled prefs',
        );
      }
    } on Object catch (error, stackTrace) {
      log(
        'POST $path error body=$body',
        error: error,
        stackTrace: stackTrace,
        name: 'NotifyRemoteDataSource',
      );
    }
  }

  void _log(String message) {
    log(message, name: 'NotifyRemoteDataSource');
  }
}
