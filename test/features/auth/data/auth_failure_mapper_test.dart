import 'dart:async';
import 'dart:io';

import 'package:devsync_open_source_collaboration_app/core/error/failures.dart';
import 'package:devsync_open_source_collaboration_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/auth/data/datasources/github_device_oauth.dart';
import 'package:devsync_open_source_collaboration_app/features/auth/data/mappers/auth_failure_mapper.dart';
import 'package:devsync_open_source_collaboration_app/features/auth/domain/failures/auth_failures.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

void main() {
  test('maps requires-recent-login to the delete message', () {
    final failure = mapAuthError(
      FirebaseAuthException(code: 'requires-recent-login'),
    );

    expect(failure, isA<AuthFailure>());
    expect(failure.message, 'Sign in again, then delete your account');
  });

  test('maps invalid-credential to invalid email or password', () {
    final failure = mapAuthError(
      FirebaseAuthException(code: 'invalid-credential'),
    );

    expect(failure, isA<AuthFailure>());
    expect(failure.message, 'Invalid email or password');
  });

  test('maps cancelled social sign-in', () {
    final failure = mapAuthError(const AuthCancelledException());

    expect(failure, isA<CancelledFailure>());
  });

  test('maps Google-only account to GoogleOnlyAccountFailure', () {
    final failure = mapAuthError(const GoogleOnlyAccountException());

    expect(failure, isA<GoogleOnlyAccountFailure>());
    expect(
      failure.message,
      'This account uses Google. Sign in with Google instead — '
      'there is no password to reset.',
    );
  });

  test('maps Firebase network-request-failed to NetworkFailure', () {
    final failure = mapAuthError(
      FirebaseAuthException(code: 'network-request-failed'),
    );

    expect(failure, isA<NetworkFailure>());
    expect(
      failure.message,
      'No internet connection. Check Wi‑Fi or mobile data and try again.',
    );
  });

  test('maps SocketException to NetworkFailure', () {
    final failure = mapAuthError(const SocketException('Failed host lookup'));

    expect(failure, isA<NetworkFailure>());
  });

  test('maps TimeoutException to NetworkFailure', () {
    final failure = mapAuthError(TimeoutException('lookup'));

    expect(failure, isA<NetworkFailure>());
  });

  test('maps Google interrupted to NetworkFailure', () {
    final failure = mapAuthError(
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.interrupted,
        description: 'Interrupted',
      ),
    );

    expect(failure, isA<NetworkFailure>());
  });

  test('maps Google unknownError with network description to NetworkFailure', () {
    final failure = mapAuthError(
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.unknownError,
        description: 'Network error while contacting Google',
      ),
    );

    expect(failure, isA<NetworkFailure>());
  });

  test('maps Google canceled to CancelledFailure', () {
    final failure = mapAuthError(
      const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
    );

    expect(failure, isA<CancelledFailure>());
  });

  test('maps GitHub network OAuth exception to NetworkFailure', () {
    final failure = mapAuthError(
      const GitHubDeviceOAuthException(
        'No internet connection. Check Wi‑Fi or mobile data and try again.',
        code: 'network',
      ),
    );

    expect(failure, isA<NetworkFailure>());
  });
}
