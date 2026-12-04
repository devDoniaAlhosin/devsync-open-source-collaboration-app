import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'package:devsync_open_source_collaboration_app/core/error/failures.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/repositories/firestore_feedback_repository.dart';

import 'firestore_feedback_repository_test.mocks.dart';

@GenerateMocks([
  FirebaseFirestore,
  FirebaseAuth,
  User,
  CollectionReference,
  Query,
  QuerySnapshot,
  QueryDocumentSnapshot,
])
void main() {
  group('FirestoreFeedbackRepository', () {
    late MockFirebaseFirestore firestore;
    late MockFirebaseAuth auth;
    late MockUser user;
    late MockCollectionReference<Map<String, dynamic>> collection;
    late MockQuery<Map<String, dynamic>> query;
    late MockQuerySnapshot<Map<String, dynamic>> snapshot;
    late MockQueryDocumentSnapshot<Map<String, dynamic>> document;
    late FirestoreFeedbackRepository repository;

    setUp(() {
      firestore = MockFirebaseFirestore();
      auth = MockFirebaseAuth();
      user = MockUser();
      collection = MockCollectionReference<Map<String, dynamic>>();
      query = MockQuery<Map<String, dynamic>>();
      snapshot = MockQuerySnapshot<Map<String, dynamic>>();
      document = MockQueryDocumentSnapshot<Map<String, dynamic>>();

      when(auth.currentUser).thenReturn(user);
      when(user.uid).thenReturn('user-123');
      when(firestore.collection('feedbacks')).thenReturn(collection);
      when(collection.where('userId', isEqualTo: 'user-123')).thenReturn(query);
      when(query.get()).thenAnswer((_) async => snapshot);
      when(snapshot.docs).thenReturn([document]);
      when(document.id).thenReturn('user-123_project-1');
      when(document.data()).thenReturn({
        'userId': 'user-123',
        'projectId': 'project-1',
        'action': 'like',
        'updatedAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
        'promptVersion': 'v2',
      });

      repository = FirestoreFeedbackRepository(
        firestore: firestore,
        auth: auth,
      );
    });

    test(
      'queries only the authenticated user and parses current schema',
      () async {
        final result = await repository.getUserFeedback();

        result.fold(
          (failure) => fail('Expected success, got ${failure.message}'),
          (records) {
            expect(records, hasLength(1));
            expect(records.single.userId, 'user-123');
            expect(records.single.projectId, 'project-1');
            expect(records.single.action, 'like');
            expect(records.single.timestamp, DateTime(2026, 12, 1));
            expect(records.single.promptVersion, 'v2');
          },
        );
        verify(firestore.collection('feedbacks')).called(1);
        verify(collection.where('userId', isEqualTo: 'user-123')).called(1);
        verify(query.get()).called(1);
        verifyNever(collection.doc(any));
      },
    );

    test('accepts legacy timestamp field and missing timestamp', () async {
      when(document.data()).thenReturn({
        'userId': 'user-123',
        'projectId': 'project-1',
        'action': 'skip',
      });

      final result = await repository.getUserFeedback();

      result.fold(
        (failure) => fail('Expected success, got ${failure.message}'),
        (records) {
          expect(records.single.action, 'skip');
          expect(records.single.timestamp, isNull);
        },
      );
    });

    test('requires an authenticated user', () async {
      when(auth.currentUser).thenReturn(null);

      final result = await repository.getUserFeedback();

      result.fold(
        (failure) => expect(failure, isA<AuthFailure>()),
        (_) => fail('Expected an authentication failure'),
      );
      verifyNever(firestore.collection(any));
    });

    test(
      'maps permission errors to an actionable permission failure',
      () async {
        when(query.get()).thenThrow(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );

        final result = await repository.getUserFeedback();

        result.fold(
          (failure) => expect(failure, isA<PermissionFailure>()),
          (_) => fail('Expected a permission failure'),
        );
      },
    );

    test(
      'maps unexpected Firebase errors without exposing raw details',
      () async {
        when(query.get()).thenThrow(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'failed-precondition',
            message: 'internal backend details',
          ),
        );

        final result = await repository.getUserFeedback();

        result.fold((failure) {
          expect(failure, isA<UnexpectedFailure>());
          expect(failure.message, isNot(contains('internal backend details')));
        }, (_) => fail('Expected a failure'));
      },
    );
  });
}
