import 'package:devsync_open_source_collaboration_app/features/matching/data/datasources/auth_token_provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeFirebaseAuth extends Fake implements FirebaseAuth {
  _FakeFirebaseAuth([this._user]);

  final User? _user;

  @override
  User? get currentUser => _user;
}

class _FakeUser extends Fake implements User {
  _FakeUser({this.onGetIdToken});

  final Future<String?> Function(bool forceRefresh)? onGetIdToken;
  final List<bool> forceRefreshCalls = [];

  @override
  Future<String?> getIdToken([bool? forceRefresh = false]) async {
    final refresh = forceRefresh ?? false;
    forceRefreshCalls.add(refresh);
    return onGetIdToken?.call(refresh);
  }
}

void main() {
  group('FirebaseAuthTokenProvider', () {
    test('returns ID token when user is signed in', () async {
      const testToken = 'test-firebase-id-token-123';
      final fakeUser = _FakeUser(onGetIdToken: (_) async => testToken);
      final provider = FirebaseAuthTokenProvider(_FakeFirebaseAuth(fakeUser));

      final token = await provider.getIdToken();

      expect(token, testToken);
      expect(fakeUser.forceRefreshCalls, [false]);
    });

    test('returns null when no user is signed in', () async {
      final provider = FirebaseAuthTokenProvider(_FakeFirebaseAuth());

      final token = await provider.getIdToken();

      expect(token, isNull);
    });

    test('forces token refresh when requested', () async {
      const refreshedToken = 'refreshed-token-456';
      final fakeUser = _FakeUser(onGetIdToken: (_) async => refreshedToken);
      final provider = FirebaseAuthTokenProvider(_FakeFirebaseAuth(fakeUser));

      final token = await provider.getIdToken(forceRefresh: true);

      expect(token, refreshedToken);
      expect(fakeUser.forceRefreshCalls, [true]);
    });

    test('throws AuthTokenException when Firebase auth fails', () async {
      final fakeUser = _FakeUser(
        onGetIdToken: (_) => throw FirebaseAuthException(code: 'token-expired'),
      );
      final provider = FirebaseAuthTokenProvider(_FakeFirebaseAuth(fakeUser));

      expect(() => provider.getIdToken(), throwsA(isA<AuthTokenException>()));
    });

    test('throws AuthTokenException on unexpected errors', () async {
      final fakeUser = _FakeUser(
        onGetIdToken: (_) => throw Exception('Network error'),
      );
      final provider = FirebaseAuthTokenProvider(_FakeFirebaseAuth(fakeUser));

      expect(() => provider.getIdToken(), throwsA(isA<AuthTokenException>()));
    });
  });
}
