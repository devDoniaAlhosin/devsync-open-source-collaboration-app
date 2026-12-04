import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' show ClientException;

import '../../../../core/error/failures.dart';
import '../../domain/failures/auth_failures.dart';
import '../datasources/auth_email_api.dart';
import '../datasources/auth_remote_data_source.dart';
import '../datasources/github_device_oauth.dart';

bool _looksLikeNetworkMessage(String? text) {
  if (text == null || text.isEmpty) return false;
  final lower = text.toLowerCase();
  return lower.contains('network') ||
      lower.contains('internet') ||
      lower.contains('connection') ||
      lower.contains('timeout') ||
      lower.contains('unreachable') ||
      lower.contains('socket') ||
      lower.contains('offline') ||
      lower.contains('host');
}

Failure mapAuthError(Object error) {
  if (error is AuthEmailApiException) {
    if (error.statusCode == 0) return const NetworkFailure();
    return AuthFailure(error.message);
  }
  if (error is AuthCancelledException) {
    return const CancelledFailure();
  }
  if (error is GitHubDeviceOAuthException) {
    if (error.isCancelled) return const CancelledFailure();
    if (error.code == 'network' || _looksLikeNetworkMessage(error.message)) {
      return const NetworkFailure();
    }
    return AuthFailure(error.message);
  }
  if (error is EmailNotVerifiedException) {
    return EmailNotVerifiedFailure(email: error.email);
  }
  if (error is GoogleOnlyAccountException) {
    return const GoogleOnlyAccountFailure();
  }
  if (error is SocketException ||
      error is TimeoutException ||
      error is HandshakeException ||
      error is ClientException) {
    return const NetworkFailure();
  }
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return const AuthFailure('Invalid email or password');
      case 'email-already-in-use':
        return const AuthFailure('An account already exists for that email');
      case 'weak-password':
        return const ValidationFailure(
          'Password is too weak',
          field: 'password',
        );
      case 'invalid-email':
        return const ValidationFailure(
          'Enter a valid email address',
          field: 'email',
        );
      case 'requires-recent-login':
        return const AuthFailure('Sign in again, then delete your account');
      case 'network-request-failed':
        return const NetworkFailure();
      case 'account-exists-with-different-credential':
        return const AuthFailure(
          'An account already exists with a different sign-in method',
        );
      case 'operation-not-allowed':
        return const AuthFailure(
          'This sign-in method is not enabled. Check Firebase Console.',
        );
      default:
        if (_looksLikeNetworkMessage(error.message)) {
          return const NetworkFailure();
        }
        return AuthFailure(
          error.message ?? 'Authentication failed (${error.code})',
        );
    }
  }
  if (error is GoogleSignInException) {
    if (error.code == GoogleSignInExceptionCode.canceled) {
      return const CancelledFailure();
    }
    if (error.code == GoogleSignInExceptionCode.interrupted ||
        _looksLikeNetworkMessage(error.description)) {
      return const NetworkFailure();
    }
    return AuthFailure(error.description ?? 'Google Sign-In failed');
  }
  return const UnexpectedFailure();
}
