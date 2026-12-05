import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/constants/firestore_collections.dart';
import '../../../projects/domain/entities/project.dart';
import '../../domain/entities/collaboration_request.dart';
import '../models/request_model.dart';

class RequestsRemoteDataSource {
  RequestsRemoteDataSource({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection(FirestoreCollections.requests);

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection(FirestoreCollections.users);

  static bool isPlaceholderName(String? name) {
    final n = (name ?? '').trim().toLowerCase();
    return n.isEmpty || n == 'contributor' || n == 'developer';
  }

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw StateError('User is not authenticated.');
    }
    return uid;
  }

  Future<List<RequestItem>> fetchRequests() async {
    final uid = _uid;

    final results = await Future.wait([
      _requests.where('senderId', isEqualTo: uid).get(),
      _requests.where('ownerId', isEqualTo: uid).get(),
    ]);

    final docs = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};

    for (final result in results) {
      for (final doc in result.docs) {
        docs[doc.id] = doc;
      }
    }

    final raw = docs.values
        .map((doc) => RequestModel.fromFirestore(doc, currentUserId: uid))
        .toList();

    final items = await _enrichRequestItems(raw);

    items.sort((a, b) {
      final aDate = a.createdAt ?? DateTime(2000);
      final bDate = b.createdAt ?? DateTime(2000);
      return bDate.compareTo(aDate);
    });

    return items;
  }

  /// Emits whether the signed-in user has a pending / isNew received request.
  Stream<bool> watchHasPendingReceived() {
    return _auth.authStateChanges().asyncExpand((user) {
      if (user == null) return Stream.value(false);
      return _requests
          .where('ownerId', isEqualTo: user.uid)
          .where('status', whereIn: const ['pending', 'isNew'])
          .limit(1)
          .snapshots()
          .map((snapshot) => snapshot.docs.isNotEmpty);
    });
  }

  /// Sent requests that block another join attempt for the same project.
  Future<Set<String>> fetchUnavailableProjectIds() async {
    final uid = _uid;
    final snapshot = await _requests.where('senderId', isEqualTo: uid).get();
    return unavailableProjectIdsFrom(snapshot.docs.map((doc) => doc.data()));
  }

  /// `pending` / `isNew` / `accepted` project IDs from raw request docs.
  static Set<String> unavailableProjectIdsFrom(
    Iterable<Map<String, dynamic>> requests,
  ) {
    final ids = <String>{};
    for (final data in requests) {
      final status = data['status'];
      if (status != 'pending' && status != 'isNew' && status != 'accepted') {
        continue;
      }
      final projectId = (data['projectId'] as String?)?.trim() ?? '';
      if (projectId.isNotEmpty) ids.add(projectId);
    }
    return ids;
  }

  Future<RequestItem> createRequest({required RequestItem item}) async {
    final uid = _uid;
    final projectId = item.projectId.trim();
    final ownerId = item.ownerId?.trim() ?? '';

    if (projectId.isEmpty || ownerId.isEmpty) {
      throw ArgumentError('Project ID and owner ID are required.');
    }

    if (ownerId == uid) {
      throw ArgumentError('You cannot request to join your own project.');
    }

    // Deterministic id: one request document per (sender, project), enforced
    // by Firestore itself instead of a "query then write" race.
    final requestId = '${uid}_$projectId';
    if (utf8.encode(requestId).length > 1500) {
      throw ArgumentError('Project ID is too long.');
    }

    final ref = _requests.doc(requestId);
    final projectRef = _firestore
        .collection(FirestoreCollections.projects)
        .doc(projectId);

    final authUser = _auth.currentUser;
    final profile = await _loadUserPublicProfile(uid);
    final authFallback = (authUser?.displayName?.trim().isNotEmpty == true)
        ? authUser!.displayName!.trim()
        : (authUser?.email?.split('@').first ?? 'Contributor');

    // Never persist the placeholder "Contributor" when we have a real name.
    final resolvedDisplayName = !isPlaceholderName(item.displayName)
        ? item.displayName.trim()
        : (!isPlaceholderName(profile?.displayName)
              ? profile!.displayName
              : authFallback);

    final model = RequestModel(
      id: requestId,
      projectId: projectId,
      senderId: uid,
      ownerId: ownerId,
      initials: initialsFromTitle(resolvedDisplayName),
      title: item.title,
      subtitle: item.subtitle,
      status: RequestStatus.pending,
      type: RequestType.sent,
      message: item.message,
      displayName: resolvedDisplayName,
      targetName: item.targetName,
      matchPercent: item.matchPercent,
      matchSummary: item.matchSummary,
      repositoryCount: item.repositoryCount > 0
          ? item.repositoryCount
          : (profile?.repos ?? 0),
      commitCount: item.commitCount > 0
          ? item.commitCount
          : (profile?.commits ?? 0),
      languageCount: item.languageCount > 0
          ? item.languageCount
          : (profile?.languageCount ?? 0),
      skills: item.skills.isNotEmpty
          ? item.skills
          : (profile?.skills ?? const <String>[]),
    );

    await _firestore.runTransaction<void>((transaction) async {
      // Read both documents before any write (Firestore transaction rule).
      final projectSnapshot = await transaction.get(projectRef);
      final existing = await transaction.get(ref);

      if (!projectSnapshot.exists) {
        throw StateError('Project not found.');
      }

      final projectData = projectSnapshot.data() ?? const <String, dynamic>{};
      final projectOwnerId = (projectData['ownerId'] as String?)?.trim() ?? '';
      if (projectOwnerId.isEmpty) {
        throw StateError('This project has no owner yet.');
      }
      if (projectOwnerId != ownerId) {
        throw StateError('The project owner changed. Refresh and try again.');
      }

      if (existing.exists) {
        final status = existing.data()?['status'];
        if (status == 'pending' || status == 'isNew') {
          throw StateError('You already have a pending request.');
        }
        if (status != 'declined') {
          throw StateError('You have already been accepted for this project.');
        }
      }

      transaction.set(ref, model.toFirestore());

      if (!existing.exists) {
        // One counter increment per request document. A declined request is
        // re-opened on the same deterministic document, so it never
        // double-counts. Rules allow this single counter-only diff.
        transaction.update(projectRef, {
          'requestsCount': FieldValue.increment(1),
        });
      }
    });

    final saved = await ref.get();
    return RequestModel.fromFirestore(saved, currentUserId: uid);
  }

  Future<RequestItem> updateStatus({
    required String requestId,
    required RequestStatus status,
  }) async {
    if (status != RequestStatus.accepted && status != RequestStatus.declined) {
      throw ArgumentError('Invalid request status.');
    }

    final uid = _uid;
    final ref = _requests.doc(requestId);

    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);

      if (!snapshot.exists) {
        throw StateError('Request not found.');
      }

      final data = snapshot.data()!;
      if (data['ownerId'] != uid) {
        throw StateError('You cannot respond to this request.');
      }

      if (data['status'] != 'pending' && data['status'] != 'isNew') {
        throw StateError('Request is no longer pending.');
      }

      // Rules allow only status + respondedAt on owner respond.
      final subtitle = switch (status) {
        RequestStatus.accepted => 'Accepted',
        RequestStatus.declined => 'Declined',
        RequestStatus.pending || RequestStatus.isNew => 'Pending',
      };

      transaction.update(ref, {
        'status': status.name,
        'respondedAt': FieldValue.serverTimestamp(),
      });

      return RequestModel.fromFirestore(
        snapshot,
        currentUserId: uid,
      ).copyWith(
        status: status,
        subtitle: subtitle,
        respondedAt: DateTime.now(),
      );
    });
  }

  Future<List<RequestItem>> _enrichRequestItems(
    List<RequestItem> items,
  ) async {
    final needsEnrichment = items.any(
      (item) =>
          isPlaceholderName(item.displayName) ||
          (item.repositoryCount == 0 &&
              item.commitCount == 0 &&
              item.languageCount == 0),
    );
    if (!needsEnrichment) return items;

    final cache = <String, _UserPublicProfile?>{};
    final out = <RequestItem>[];
    for (final item in items) {
      final senderId = item.senderId?.trim() ?? '';
      if (senderId.isEmpty) {
        out.add(item);
        continue;
      }

      final needsName = isPlaceholderName(item.displayName);
      final needsStats =
          item.repositoryCount == 0 &&
          item.commitCount == 0 &&
          item.languageCount == 0;
      if (!needsName && !needsStats) {
        out.add(item);
        continue;
      }

      if (!cache.containsKey(senderId)) {
        cache[senderId] = await _loadUserPublicProfile(senderId);
      }
      final resolved = cache[senderId];
      if (resolved == null) {
        out.add(item);
        continue;
      }

      final name = needsName ? resolved.displayName : item.displayName;
      out.add(
        item.copyWith(
          displayName: name,
          initials: initialsFromTitle(name),
          repositoryCount: needsStats
              ? resolved.repos
              : item.repositoryCount,
          commitCount: needsStats ? resolved.commits : item.commitCount,
          languageCount: needsStats
              ? resolved.languageCount
              : item.languageCount,
          skills: item.skills.isEmpty ? resolved.skills : item.skills,
        ),
      );
    }
    return out;
  }

  Future<_UserPublicProfile?> _loadUserPublicProfile(String uid) async {
    try {
      final snap = await _users.doc(uid).get();
      if (!snap.exists) return null;
      final data = snap.data() ?? const <String, dynamic>{};
      final profileMap = data['profile'];
      final topName = (data['displayName'] as String?)?.trim() ?? '';
      String name = topName;
      var repos = 0;
      var commits = 0;
      var languageCount = 0;
      var skills = const <String>[];

      if (profileMap is Map) {
        final map = Map<String, dynamic>.from(profileMap);
        final profileName = (map['name'] as String?)?.trim() ?? '';
        if (profileName.isNotEmpty) name = profileName;
        repos = map['repos'] is num ? (map['repos'] as num).toInt() : 0;
        commits = map['commits'] is num ? (map['commits'] as num).toInt() : 0;
        languageCount = map['languageCount'] is num
            ? (map['languageCount'] as num).toInt()
            : 0;
        skills = map['skills'] is List
            ? (map['skills'] as List).whereType<String>().toList()
            : const <String>[];
      }

      if (isPlaceholderName(name)) return null;
      return _UserPublicProfile(
        displayName: name,
        initials: initialsFromTitle(name),
        repos: repos,
        commits: commits,
        languageCount: languageCount,
        skills: skills,
      );
    } catch (_) {
      return null;
    }
  }
}

class _UserPublicProfile {
  const _UserPublicProfile({
    required this.displayName,
    required this.initials,
    required this.repos,
    required this.commits,
    required this.languageCount,
    required this.skills,
  });

  final String displayName;
  final String initials;
  final int repos;
  final int commits;
  final int languageCount;
  final List<String> skills;
}
