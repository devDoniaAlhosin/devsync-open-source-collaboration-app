import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'package:devsync_open_source_collaboration_app/core/error/failures.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/datasources/matching_feedback_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/repositories/matching_feedback_repository_impl.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/match_feedback_action.dart';

import 'matching_feedback_remote_data_source_test.mocks.dart';

@GenerateMocks([
  FirebaseFirestore,
  FirebaseAuth,
  User,
  CollectionReference,
  DocumentReference,
  Transaction,
  DocumentSnapshot,
])
void main() {
  group('MatchingFeedbackRemoteDataSource', () {
    late MockFirebaseFirestore firestore;
    late MockFirebaseAuth auth;
    late MockUser user;
    late MockCollectionReference<Map<String, dynamic>> collection;
    late MockDocumentReference<Map<String, dynamic>> document;
    late MatchingFeedbackRemoteDataSource dataSource;

    setUp(() {
      firestore = MockFirebaseFirestore();
      auth = MockFirebaseAuth();
      user = MockUser();
      collection = MockCollectionReference<Map<String, dynamic>>();
      document = MockDocumentReference<Map<String, dynamic>>();

      when(auth.currentUser).thenReturn(user);
      when(user.uid).thenReturn('user-123');
      when(firestore.collection('feedbacks')).thenReturn(collection);
      when(collection.doc('user-123_project-1')).thenReturn(document);
      when(document.set(any)).thenAnswer((_) async {});
      when(document.delete()).thenAnswer((_) async {});

      dataSource = MatchingFeedbackRemoteDataSource(
        firestore: firestore,
        auth: auth,
      );
    });

    test('writes user-scoped like feedback with a server timestamp', () async {
      final previous = await dataSource.saveFeedback(
        projectId: ' project-1 ',
        action: MatchFeedbackAction.like,
        promptVersion: ' v2 ',
      );

      expect(previous, isNull);
      verify(firestore.collection('feedbacks')).called(1);
      verify(collection.doc('user-123_project-1')).called(1);

      final payload =
          verify(document.set(captureAny)).captured.single
              as Map<String, dynamic>;
      expect(payload['userId'], 'user-123');
      expect(payload['projectId'], 'project-1');
      expect(payload['action'], 'like');
      expect(payload['promptVersion'], 'v2');
      expect(payload['updatedAt'], isA<FieldValue>());
    });

    test('persists skip as the valid feedback action', () async {
      await dataSource.saveFeedback(
        projectId: 'project-1',
        action: MatchFeedbackAction.skip,
      );

      final payload =
          verify(document.set(captureAny)).captured.single
              as Map<String, dynamic>;
      expect(payload['userId'], 'user-123');
      expect(payload['projectId'], 'project-1');
      expect(payload['action'], 'skip');
      expect(payload['updatedAt'], isA<FieldValue>());
    });

    test('clears feedback without reading the document first', () async {
      await dataSource.clearFeedback(projectId: ' project-1 ');

      verify(document.delete()).called(1);
    });

    test(
      'rejects invalid project IDs before attempting a Firestore write',
      () async {
        expect(
          () async => dataSource.saveFeedback(
            projectId: 'owner/repo',
            action: MatchFeedbackAction.skip,
          ),
          throwsArgumentError,
        );
        verifyNever(document.set(any));
      },
    );

    test('requires an authenticated user before attempting a write', () async {
      when(auth.currentUser).thenReturn(null);

      expect(
        () async => dataSource.saveFeedback(
          projectId: 'project-1',
          action: MatchFeedbackAction.like,
        ),
        throwsStateError,
      );
      verifyNever(firestore.collection(any));
    });

    test('maps rejected Firestore writes to a permission failure', () async {
      when(document.set(any)).thenThrow(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );
      final repository = MatchingFeedbackRepositoryImpl(
        remoteDataSource: dataSource,
      );

      final result = await repository.saveFeedback(
        projectId: 'project-1',
        action: MatchFeedbackAction.skip,
      );

      result.fold(
        (failure) => expect(failure, isA<PermissionFailure>()),
        (_) => fail('Expected Firestore permission failure'),
      );
    });

    test('maps expired authentication to an auth failure', () async {
      when(document.set(any)).thenThrow(
        FirebaseException(plugin: 'cloud_firestore', code: 'unauthenticated'),
      );
      final repository = MatchingFeedbackRepositoryImpl(
        remoteDataSource: dataSource,
      );

      final result = await repository.saveFeedback(
        projectId: 'project-1',
        action: MatchFeedbackAction.like,
      );

      result.fold(
        (failure) => expect(failure, isA<AuthFailure>()),
        (_) => fail('Expected authentication failure'),
      );
    });

    test(
      'keeps unexpected Firestore details out of the user message',
      () async {
        when(document.set(any)).thenThrow(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unknown',
            message: 'private backend detail',
          ),
        );
        final repository = MatchingFeedbackRepositoryImpl(
          remoteDataSource: dataSource,
        );

        final result = await repository.saveFeedback(
          projectId: 'project-1',
          action: MatchFeedbackAction.like,
        );

        result.fold((failure) {
          expect(failure.message, 'Could not save your rating. Please retry.');
          expect(failure.message, isNot(contains('private backend detail')));
        }, (_) => fail('Expected unexpected Firestore failure'));
      },
    );
  });
}
