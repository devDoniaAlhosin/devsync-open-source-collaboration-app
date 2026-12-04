import 'package:devsync_open_source_collaboration_app/core/error/failures.dart';
import 'package:devsync_open_source_collaboration_app/core/result/result.dart';
import 'package:devsync_open_source_collaboration_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('signInWithGoogle returns NetworkFailure when offline probe fails', () async {
    final repo = AuthRepositoryImpl(
      AuthRemoteDataSource(),
      onlineProbe: () async => false,
    );

    final result = await repo.signInWithGoogle();

    expect(result, isA<FailureResult<void>>());
    final failure = (result as FailureResult<void>).failure;
    expect(failure, isA<NetworkFailure>());
    expect(
      failure.message,
      'No internet connection. Check Wi‑Fi or mobile data and try again.',
    );
  });

  test('signInWithGitHub returns NetworkFailure when offline probe fails', () async {
    final repo = AuthRepositoryImpl(
      AuthRemoteDataSource(),
      onlineProbe: () async => false,
    );

    final result = await repo.signInWithGitHub();

    expect(result, isA<FailureResult<void>>());
    final failure = (result as FailureResult<void>).failure;
    expect(failure, isA<NetworkFailure>());
    expect(
      failure.message,
      'No internet connection. Check Wi‑Fi or mobile data and try again.',
    );
  });
}
