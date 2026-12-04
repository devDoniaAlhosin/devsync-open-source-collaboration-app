import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/prompt_quality_metrics_model.dart';
import '../../domain/entities/prompt_quality_metrics.dart';
import 'auth_token_provider.dart';

class PromptQualityRemoteDataSource {
  PromptQualityRemoteDataSource({
    required AuthTokenProvider authTokenProvider,
    String? baseUrl,
    HttpClient? client,
    this.requestTimeout = const Duration(seconds: 20),
  }) : _authTokenProvider = authTokenProvider,
       _baseUrl = baseUrl ?? _defaultApiBase(),
       _ownsClient = client == null,
       _client = client ?? HttpClient();

  final AuthTokenProvider _authTokenProvider;
  final String _baseUrl;
  final HttpClient _client;
  final bool _ownsClient;
  final Duration requestTimeout;

  static String _defaultApiBase() {
    const override = String.fromEnvironment('DEVSYNC_API_BASE');
    return override.isNotEmpty
        ? override
        : 'https://devsync-backend-two.vercel.app';
  }

  Future<PromptQualityMetrics> getMetrics() async {
    try {
      final token = await _authTokenProvider
          .getIdToken(forceRefresh: true)
          .timeout(requestTimeout);
      if (token == null || token.trim().isEmpty) {
        throw const PromptQualityApiException(
          'Sign in to view prompt quality.',
          statusCode: HttpStatus.unauthorized,
        );
      }

      final base = _baseUrl.replaceFirst(RegExp(r'/+$'), '');
      final request = await _client
          .getUrl(Uri.parse('$base/analytics/prompt-quality'))
          .timeout(requestTimeout);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(requestTimeout);
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw PromptQualityApiException(
          _messageForStatus(response.statusCode),
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected a prompt quality response.');
      }
      return PromptQualityMetricsModel.fromJson(decoded);
    } on PromptQualityApiException {
      rethrow;
    } on AuthTokenException {
      throw const PromptQualityApiException(
        'Sign in to view prompt quality.',
        statusCode: HttpStatus.unauthorized,
      );
    } on TimeoutException {
      throw const PromptQualityApiException(
        'Prompt quality is taking too long. Please retry.',
        statusCode: HttpStatus.requestTimeout,
      );
    } on SocketException {
      throw const PromptQualityApiException(
        'Cannot reach prompt quality analytics. Check your connection.',
      );
    } on HttpException {
      throw const PromptQualityApiException(
        'Cannot reach prompt quality analytics. Please retry.',
      );
    } on FormatException {
      throw const PromptQualityApiException(
        'Prompt quality analytics returned invalid data.',
      );
    } catch (_) {
      throw const PromptQualityApiException(
        'Prompt quality analytics are unavailable right now.',
      );
    }
  }

  void close() {
    if (_ownsClient) _client.close(force: true);
  }

  static String _messageForStatus(int statusCode) => switch (statusCode) {
    HttpStatus.unauthorized => 'Sign in to view prompt quality.',
    HttpStatus.forbidden => 'Developer access is required for prompt quality.',
    HttpStatus.serviceUnavailable =>
      'Prompt quality analytics are not configured yet.',
    _ => 'Could not load prompt quality analytics. Please retry.',
  };
}

class PromptQualityApiException implements Exception {
  const PromptQualityApiException(this.message, {this.statusCode = 0});

  final String message;
  final int statusCode;
}
