import 'dart:developer' as developer;

import 'package:firebase_core/firebase_core.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/result/result.dart';
import '../../domain/entities/match_feedback_action.dart';
import '../../domain/repositories/matching_feedback_repository.dart';
import '../datasources/matching_feedback_remote_data_source.dart';

class MatchingFeedbackRepositoryImpl implements MatchingFeedbackRepository {
  const MatchingFeedbackRepositoryImpl({
    required MatchingFeedbackRemoteDataSource remoteDataSource,
  }) : _remoteDataSource = remoteDataSource;

  final MatchingFeedbackRemoteDataSource _remoteDataSource;

  @override
  Future<Result<MatchFeedbackAction?>> saveFeedback({
    required String projectId,
    required MatchFeedbackAction action,
    String? promptVersion,
  }) async {
    try {
      final previousAction = await _remoteDataSource.saveFeedback(
        projectId: projectId,
        action: action,
        promptVersion: promptVersion,
      );
      return Success(previousAction);
    } on StateError {
      return const FailureResult(AuthFailure('Sign in to save your feedback.'));
    } on ArgumentError catch (error) {
      return FailureResult(
        ValidationFailure(error.message?.toString() ?? 'Invalid project ID.'),
      );
    } on FirebaseException catch (error, stackTrace) {
      _logFirebaseFailure(error, stackTrace);
      return _firebaseFailure(error);
    } catch (error, stackTrace) {
      developer.log(
        'Unexpected matching feedback save error (${error.runtimeType}).',
        name: 'devsync.matching.feedback',
        stackTrace: stackTrace,
      );
      return const FailureResult(
        UnexpectedFailure('Could not save your rating. Please retry.'),
      );
    }
  }

  @override
  Future<Result<void>> clearFeedback({required String projectId}) async {
    try {
      await _remoteDataSource.clearFeedback(projectId: projectId);
      return const Success(null);
    } on StateError {
      return const FailureResult(AuthFailure('Sign in to save your feedback.'));
    } on ArgumentError catch (error) {
      return FailureResult(
        ValidationFailure(error.message?.toString() ?? 'Invalid project ID.'),
      );
    } on FirebaseException catch (error, stackTrace) {
      _logFirebaseFailure(error, stackTrace);
      return _firebaseFailure(error);
    } catch (error, stackTrace) {
      developer.log(
        'Unexpected matching feedback undo error (${error.runtimeType}).',
        name: 'devsync.matching.feedback',
        stackTrace: stackTrace,
      );
      return const FailureResult(
        UnexpectedFailure('Could not update your rating. Please retry.'),
      );
    }
  }

  void _logFirebaseFailure(FirebaseException error, StackTrace stackTrace) {
    developer.log(
      'Matching feedback Firestore request failed (${error.code}).',
      name: 'devsync.matching.feedback',
      stackTrace: stackTrace,
    );
  }

  FailureResult<T> _firebaseFailure<T>(FirebaseException error) {
    switch (error.code) {
      case 'permission-denied':
        return const FailureResult(PermissionFailure());
      case 'unauthenticated':
        return const FailureResult(
          AuthFailure('Sign in to save your feedback.'),
        );
      case 'unavailable':
      case 'deadline-exceeded':
      case 'network-request-failed':
        return const FailureResult(NetworkFailure());
      case 'not-found':
        return const FailureResult(NotFoundFailure());
      default:
        return const FailureResult(
          UnexpectedFailure('Could not save your rating. Please retry.'),
        );
    }
  }
}
