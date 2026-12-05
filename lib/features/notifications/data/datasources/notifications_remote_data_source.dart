import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/constants/firestore_collections.dart';
import '../../domain/entities/app_notification.dart';

class NotificationsRemoteDataSource {
  NotificationsRemoteDataSource({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _inbox => _firestore
      .collection(FirestoreCollections.users)
      .doc(_uid)
      .collection(FirestoreCollections.notifications);

  Future<List<AppNotification>> fetchNotifications() async {
    final snapshot = await _inbox
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get();

    return snapshot.docs.map(_fromDoc).toList(growable: false);
  }

  /// Live inbox list for the signed-in user (no pull-to-refresh needed).
  Stream<List<AppNotification>> watchNotifications() {
    return _auth.authStateChanges().asyncExpand((user) {
      if (user == null) return Stream.value(const <AppNotification>[]);
      return _firestore
          .collection(FirestoreCollections.users)
          .doc(user.uid)
          .collection(FirestoreCollections.notifications)
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots()
          .map(
            (snapshot) =>
                snapshot.docs.map(_fromDoc).toList(growable: false),
          );
    });
  }

  Future<void> markRead(String notificationId) async {
    final id = notificationId.trim();
    if (id.isEmpty) return;
    await _inbox.doc(id).update({'read': true});
  }

  /// Emits whether the signed-in user has at least one unread inbox doc.
  Stream<bool> watchHasUnread() {
    return _auth.authStateChanges().asyncExpand((user) {
      if (user == null) return Stream.value(false);
      return _firestore
          .collection(FirestoreCollections.users)
          .doc(user.uid)
          .collection(FirestoreCollections.notifications)
          .where('read', isEqualTo: false)
          .limit(1)
          .snapshots()
          .map((snapshot) => snapshot.docs.isNotEmpty);
    });
  }

  /// Writes an inbox item for [recipientUid] (peer write; rules enforce linkage).
  Future<void> createInboxItem({
    required String recipientUid,
    required String type,
    required String title,
    required String body,
    required String requestId,
    required String projectId,
  }) async {
    final recipient = recipientUid.trim();
    final id = requestId.trim();
    if (recipient.isEmpty || id.isEmpty) return;
    if (_auth.currentUser == null) return;

    final docId = '${id}_$type';
    try {
      await _firestore
          .collection(FirestoreCollections.users)
          .doc(recipient)
          .collection(FirestoreCollections.notifications)
          .doc(docId)
          .set({
            'title': title.trim().isEmpty ? 'Notification' : title.trim(),
            'body': body.trim(),
            'type': type.trim(),
            'read': false,
            'createdAt': FieldValue.serverTimestamp(),
            'requestId': id,
            'projectId': projectId.trim(),
          }, SetOptions(merge: true));
    } on Object catch (error, stackTrace) {
      log(
        'createInboxItem failed recipient=$recipient type=$type id=$docId',
        error: error,
        stackTrace: stackTrace,
        name: 'NotificationsRemoteDataSource',
      );
      rethrow;
    }
  }

  /// Newest unread inbox item for the signed-in user, if any.
  Future<AppNotification?> fetchLatestUnread() async {
    // Avoid composite index: filter unread, pick latest in memory.
    final snapshot = await _inbox.where('read', isEqualTo: false).limit(25).get();
    if (snapshot.docs.isEmpty) return null;
    final items = snapshot.docs.map(_fromDoc).toList(growable: false)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items.first;
  }

  AppNotification _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final created = data['createdAt'];
    DateTime createdAt;
    if (created is Timestamp) {
      createdAt = created.toDate();
    } else if (created is DateTime) {
      createdAt = created;
    } else {
      createdAt = DateTime.now();
    }

    return AppNotification(
      id: doc.id,
      title: (data['title'] as String?)?.trim() ?? 'Notification',
      body: (data['body'] as String?)?.trim() ?? '',
      type: (data['type'] as String?)?.trim() ?? '',
      read: data['read'] == true,
      createdAt: createdAt,
      requestId: (data['requestId'] as String?)?.trim() ?? '',
      projectId: (data['projectId'] as String?)?.trim() ?? '',
    );
  }
}
