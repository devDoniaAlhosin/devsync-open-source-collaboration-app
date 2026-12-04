import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/constants/firestore_collections.dart';

/// Splits [items] into batches of at most [size] for Firestore writes.
List<List<T>> chunkForBatch<T>(List<T> items, int size) {
  if (size < 1) {
    throw ArgumentError.value(size, 'size', 'must be >= 1');
  }
  if (items.isEmpty) return const [];
  final chunks = <List<T>>[];
  for (var i = 0; i < items.length; i += size) {
    final end = i + size > items.length ? items.length : i + size;
    chunks.add(items.sublist(i, end));
  }
  return chunks;
}

/// Removes a user's Firestore docs before Auth delete.
///
/// Order: feedbacks → matches → requests (sent, owned) → projects → views →
/// notifications → FCM tokens → `users/{uid}`.
class AccountCleanupRemoteDataSource {
  AccountCleanupRemoteDataSource({
    FirebaseFirestore? firestore,
    @visibleForTesting
    Future<void> Function(String collection, String field, String uid)?
        deleteByField,
    @visibleForTesting
    Future<void> Function(String uid, String subcollection)?
        deleteSubcollection,
    @visibleForTesting Future<void> Function(String uid)? deleteUserDoc,
  }) : _firestoreOverride = firestore,
       _deleteByFieldOverride = deleteByField,
       _deleteSubcollectionOverride = deleteSubcollection,
       _deleteUserDocOverride = deleteUserDoc;

  final FirebaseFirestore? _firestoreOverride;
  final Future<void> Function(String collection, String field, String uid)?
  _deleteByFieldOverride;
  final Future<void> Function(String uid, String subcollection)?
  _deleteSubcollectionOverride;
  final Future<void> Function(String uid)? _deleteUserDocOverride;

  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  /// Wipe order used by tests.
  static const wipeSteps = <String>[
    'feedbacks.userId',
    'matches.userId',
    'requests.senderId',
    'requests.ownerId',
    'projects.ownerId',
    'views.viewerId',
    'users.notifications',
    'users.fcmTokens',
    'githubClaims.uid',
    'users.doc',
  ];

  static const _pageSize = 200;
  static const _batchLimit = 400;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection(FirestoreCollections.users);

  /// Deletes user-owned docs for [uid]. Continues if one step fails.
  Future<void> wipeUserData(String uid) async {
    final trimmed = uid.trim();
    if (trimmed.isEmpty) return;

    await _runStep(
      () => _deleteByField(FirestoreCollections.feedbacks, 'userId', trimmed),
    );
    await _runStep(
      () => _deleteByField(FirestoreCollections.matches, 'userId', trimmed),
    );
    await _runStep(
      () => _deleteByField(FirestoreCollections.requests, 'senderId', trimmed),
    );
    await _runStep(
      () => _deleteByField(FirestoreCollections.requests, 'ownerId', trimmed),
    );
    await _runStep(
      () => _deleteByField(FirestoreCollections.projects, 'ownerId', trimmed),
    );
    await _runStep(
      () => _deleteByField(FirestoreCollections.views, 'viewerId', trimmed),
    );
    await _runStep(
      () => _deleteSubcollection(
        trimmed,
        FirestoreCollections.notifications,
      ),
    );
    await _runStep(
      () => _deleteSubcollection(trimmed, FirestoreCollections.fcmTokens),
    );
    await _runStep(
      () => _deleteByField(
        FirestoreCollections.githubClaims,
        'uid',
        trimmed,
      ),
    );
    await _runStep(() => _deleteUserDoc(trimmed));
  }

  Future<void> _runStep(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // Keep going so Auth delete can still run.
    }
  }

  Future<void> _deleteByField(
    String collection,
    String field,
    String uid,
  ) async {
    final override = _deleteByFieldOverride;
    if (override != null) {
      await override(collection, field, uid);
      return;
    }

    while (true) {
      final snapshot = await _firestore
          .collection(collection)
          .where(field, isEqualTo: uid)
          .limit(_pageSize)
          .get();
      if (snapshot.docs.isEmpty) return;
      await _commitDeletes(
        snapshot.docs.map((doc) => doc.reference).toList(growable: false),
      );
    }
  }

  Future<void> _deleteSubcollection(String uid, String subcollection) async {
    final override = _deleteSubcollectionOverride;
    if (override != null) {
      await override(uid, subcollection);
      return;
    }

    final parent = _users.doc(uid);
    while (true) {
      final snapshot = await parent
          .collection(subcollection)
          .limit(_pageSize)
          .get();
      if (snapshot.docs.isEmpty) return;
      await _commitDeletes(
        snapshot.docs.map((doc) => doc.reference).toList(growable: false),
      );
    }
  }

  Future<void> _deleteUserDoc(String uid) async {
    final override = _deleteUserDocOverride;
    if (override != null) {
      await override(uid);
      return;
    }
    await _users.doc(uid).delete();
  }

  Future<void> _commitDeletes(List<DocumentReference> refs) async {
    for (final chunk in chunkForBatch(refs, _batchLimit)) {
      final batch = _firestore.batch();
      for (final ref in chunk) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }
}
