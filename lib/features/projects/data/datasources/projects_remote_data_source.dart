import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/constants/firestore_collections.dart';
import '../../domain/entities/project.dart';
import '../../domain/entities/project_contributor.dart';
import '../../domain/entities/project_stats.dart';
import '../datasources/github_remote_data_source.dart';
import '../exceptions/projects_exceptions.dart';
import '../models/project_model.dart';

/// Firestore + GitHub reads for projects. Requests are owned by the requests feature.
class ProjectsRemoteDataSource {
  ProjectsRemoteDataSource({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
    GithubRemoteDataSource? github,
  }) : _firestore = firestore,
       _auth = auth,
       _github = github ?? GithubRemoteDataSource();

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final GithubRemoteDataSource _github;

  String? get _currentUserId => _auth.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> get _projects =>
      _firestore.collection(FirestoreCollections.projects);

  CollectionReference<Map<String, dynamic>> get _views =>
      _firestore.collection(FirestoreCollections.views);

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection(FirestoreCollections.requests);

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection(FirestoreCollections.users);

  static const _projectsPageSize = 100;

  Future<List<Project>> fetchProjects() async {
    final snapshot = await _projects.limit(_projectsPageSize).get();
    final uid = _currentUserId;
    final flags = uid == null
        ? const _ViewerRequestFlags.empty()
        : await _viewerRequestFlags(uid);

    final projects = snapshot.docs
        .map(
          (doc) => ProjectModel.fromFirestore(
            doc,
            currentUserId: uid,
            pendingRequestProjectIds: flags.pendingIds,
            joinedProjectIds: flags.joinedIds,
          ),
        )
        .toList(growable: false);

    return List<Project>.of(projects)..sort(_newestFirst);
  }

  Future<Project> fetchProject(String projectId) async {
    final snapshot = await _projects.doc(projectId).get();
    if (!snapshot.exists) throw const ProjectNotFoundException();

    final uid = _currentUserId;
    final flags = uid == null
        ? const _ViewerRequestFlags.empty()
        : await _viewerRequestFlags(uid);

    return ProjectModel.fromFirestore(
      snapshot,
      currentUserId: uid,
      pendingRequestProjectIds: flags.pendingIds,
      joinedProjectIds: flags.joinedIds,
    );
  }

  Future<ProjectStats> fetchStats(String projectId) async {
    final snapshot = await _projects.doc(projectId).get();
    if (!snapshot.exists) throw const ProjectNotFoundException();

    final project = ProjectModel.fromFirestore(
      snapshot,
      currentUserId: _currentUserId,
    );
    final owner = await _ownerFor(project);
    final github = await _resolveGithub(project);
    final weeklyViews = await _weeklyViews(projectId);

    return project.toStats(
      ownerName: owner.name,
      ownerResponseTime: owner.responseTime,
      weeklyViews: weeklyViews,
      liveGithub: github,
    );
  }

  Future<Project> upsert(Project project) async {
    final uid = _currentUserId;
    if (uid == null) throw const AuthRequiredException();

    final isNew = project.id.trim().isEmpty;
    final ref = isNew ? _projects.doc() : _projects.doc(project.id.trim());

    final ownerName = await _resolveOwnerName(
      preferred: project.ownerName,
      uid: uid,
    );
    if (ownerName.trim().isEmpty) {
      throw const ProjectValidationException(
        'A project owner name is required before saving.',
      );
    }

    final model = ProjectModel(
      id: ref.id,
      title: project.title.trim(),
      description: project.description.trim(),
      githubUrl: project.githubUrl.trim(),
      techStack: project.techStack,
      requiredContributors: project.requiredContributors,
      viewsCount: project.viewsCount,
      requestsCount: project.requestsCount,
      matchPercentage: project.matchPercentage,
      isOwner: true,
      ownerId: uid,
      ownerName: ownerName,
      createdAt: project.createdAt ?? (isNew ? DateTime.now() : null),
      hasPendingRequest: project.hasPendingRequest,
      isJoined: project.joined,
    );

    if (!isNew) {
      Project saved = model;
      await _firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(ref);
        if (!snapshot.exists) throw const ProjectNotFoundException();

        final data = snapshot.data() ?? const <String, dynamic>{};
        final ownerId = _string(data['ownerId'] ?? data['ownerUid']);
        if (ownerId.isEmpty) {
          throw const ProjectValidationException(
            'This project has no owner. Re-create it before editing.',
          );
        }
        if (ownerId != uid) throw const ProjectForbiddenException();

        final existing = ProjectModel.fromFirestore(
          snapshot,
          currentUserId: uid,
        );
        saved = model.copyWith(createdAt: existing.createdAt);

        transaction.set(
          ref,
          model.toFirestore(ownerId: uid, ownerName: ownerName, isNew: false),
          SetOptions(merge: true),
        );
      });
      return saved;
    }

    final payload = Map<String, Object?>.from(
      model.toFirestore(ownerId: uid, ownerName: ownerName, isNew: true),
    );
    payload['createdAt'] = FieldValue.serverTimestamp();
    payload['updatedAt'] = FieldValue.serverTimestamp();

    await ref.set(payload).timeout(
      const Duration(seconds: 15),
      onTimeout: () => throw TimeoutException('Saving project timed out'),
    );

    final verified = await ref
        .get(const GetOptions(source: Source.server))
        .timeout(
          const Duration(seconds: 10),
          onTimeout: () =>
              throw TimeoutException('Could not confirm Firestore write'),
        );
    if (!verified.exists) {
      throw const ProjectValidationException(
        'Project was not written to Firestore. Check rules and try again.',
      );
    }

    return model;
  }

  Future<void> delete(String projectId) async {
    final uid = _currentUserId;
    if (uid == null) throw const AuthRequiredException();

    final trimmed = projectId.trim();
    if (trimmed.isEmpty) {
      throw const ProjectValidationException('Project id is required');
    }

    final ref = _projects.doc(trimmed);
    await _firestore.runTransaction<void>((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw const ProjectNotFoundException();

      final data = snapshot.data() ?? const <String, dynamic>{};
      final ownerId = _string(data['ownerId'] ?? data['ownerUid']);
      if (ownerId.isEmpty || ownerId != uid) {
        throw const ProjectForbiddenException();
      }

      transaction.delete(ref);
    });
  }

  Future<int> fetchJoinedContributions() async {
    final uid = _currentUserId;
    if (uid == null) return 0;

    final snapshot = await _requests
        .where('ownerId', isEqualTo: uid)
        .where('status', isEqualTo: 'accepted')
        .count()
        .get();
    return snapshot.count ?? 0;
  }

  /// Accepted joiners for [projectId]. Owner query only (request read rules).
  Future<List<ProjectContributor>> fetchAcceptedContributors(
    String projectId,
  ) async {
    final uid = _currentUserId;
    final trimmed = projectId.trim();
    if (uid == null || trimmed.isEmpty) return const [];

    // Same composite as joined-count (ownerId + status); filter project client-side.
    final snapshot = await _requests
        .where('ownerId', isEqualTo: uid)
        .where('status', isEqualTo: 'accepted')
        .get();

    final contributors = <ProjectContributor>[];
    final profileCache = <String, String>{};
    for (final doc in snapshot.docs) {
      final data = doc.data();
      if (_string(data['projectId']) != trimmed) continue;
      final senderId = _string(data['senderId']);
      if (senderId.isEmpty) continue;

      var displayName = _string(data['displayName']);
      final placeholder =
          displayName.isEmpty ||
          displayName.toLowerCase() == 'contributor' ||
          displayName.toLowerCase() == 'developer';
      if (placeholder) {
        if (!profileCache.containsKey(senderId)) {
          profileCache[senderId] =
              await _resolveUserDisplayName(senderId) ?? '';
        }
        final resolved = profileCache[senderId] ?? '';
        if (resolved.isNotEmpty) displayName = resolved;
      }
      if (displayName.isEmpty) displayName = 'Contributor';

      final initials = initialsFromTitle(displayName);
      final skills = data['skills'] is List
          ? (data['skills'] as List).whereType<String>().toList()
          : const <String>[];
      final matchPercent = data['matchPercent'] is num
          ? (data['matchPercent'] as num).toInt()
          : 0;

      contributors.add(
        ProjectContributor(
          userId: senderId,
          displayName: displayName,
          initials: initials,
          skills: skills,
          matchPercent: matchPercent,
        ),
      );
    }

    contributors.sort(
      (a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );
    return contributors;
  }

  Future<void> recordView(String projectId) async {
    final uid = _currentUserId;
    if (uid == null) return;

    // UTC yyyy-MM-dd — same as rules todayKeyUtc().
    final now = DateTime.now().toUtc();
    final dayKey = '${now.year}-${_two(now.month)}-${_two(now.day)}';
    final viewRef = _views.doc('${projectId}_${uid}_$dayKey');
    final projectRef = _projects.doc(projectId);

    await _firestore.runTransaction((transaction) async {
      final projectSnapshot = await transaction.get(projectRef);
      if (!projectSnapshot.exists) return;

      final projectData = projectSnapshot.data() ?? const <String, dynamic>{};
      final ownerId = _string(
        projectData['ownerId'] ?? projectData['ownerUid'],
      );
      if (ownerId == uid) return;

      final viewSnapshot = await transaction.get(viewRef);
      if (viewSnapshot.exists) return;

      transaction.set(viewRef, {
        'projectId': projectId,
        'viewerId': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      transaction.update(projectRef, {'viewsCount': FieldValue.increment(1)});
    });
  }

  Future<_ViewerRequestFlags> _viewerRequestFlags(String uid) async {
    try {
      final snapshot = await _requests.where('senderId', isEqualTo: uid).get();
      final pendingIds = <String>{};
      final joinedIds = <String>{};
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final projectId = _string(data['projectId']);
        if (projectId.isEmpty) continue;
        switch (data['status']) {
          case 'accepted':
            joinedIds.add(projectId);
            pendingIds.remove(projectId);
          case 'pending':
          case 'isNew':
            if (!joinedIds.contains(projectId)) {
              pendingIds.add(projectId);
            }
        }
      }
      return _ViewerRequestFlags(
        pendingIds: pendingIds,
        joinedIds: joinedIds,
      );
    } catch (_) {
      return const _ViewerRequestFlags.empty();
    }
  }

  Future<_OwnerProfile> _ownerFor(ProjectModel project) async {
    final cachedName = project.ownerName.trim();
    final fallbackName = cachedName.isNotEmpty
        ? cachedName
        : (project.isOwner ? 'You' : 'Maintainer');

    if (project.ownerId.isEmpty) {
      return _OwnerProfile(fallbackName, 'Usually replies in 1 day');
    }

    try {
      final snapshot = await _users.doc(project.ownerId).get();
      final data = snapshot.data();
      final resolved = _nameFromUserDoc(data);
      final responseTime = _string(data?['responseTime'] ?? data?['replyTime']);
      return _OwnerProfile(
        resolved.isNotEmpty ? resolved : fallbackName,
        responseTime.isNotEmpty ? responseTime : 'Usually replies in 1 day',
      );
    } catch (_) {
      return _OwnerProfile(fallbackName, 'Usually replies in 1 day');
    }
  }

  /// Auth displayName → users.displayName → users.profile.name → email local → Maintainer.
  Future<String> _resolveOwnerName({
    required String preferred,
    required String uid,
  }) async {
    final fromProject = preferred.trim();
    if (fromProject.isNotEmpty) return fromProject;

    final authName = _auth.currentUser?.displayName?.trim() ?? '';
    if (authName.isNotEmpty) return authName;

    try {
      final snapshot = await _users.doc(uid).get();
      final fromDoc = _nameFromUserDoc(snapshot.data());
      if (fromDoc.isNotEmpty) return fromDoc;
    } catch (_) {
      // Fall through to email / default.
    }

    final email = _auth.currentUser?.email?.trim() ?? '';
    if (email.contains('@')) {
      final local = email.split('@').first.trim();
      if (local.isNotEmpty) return local;
    }

    return 'Maintainer';
  }

  String _nameFromUserDoc(Map<String, dynamic>? data) {
    if (data == null) return '';
    final displayName = _string(data['displayName']);
    if (displayName.isNotEmpty) return displayName;

    final profile = data['profile'];
    if (profile is Map) {
      final profileName = _string(profile['name']);
      if (profileName.isNotEmpty) return profileName;
    }
    return '';
  }

  Future<String?> _resolveUserDisplayName(String uid) async {
    try {
      final snapshot = await _users.doc(uid).get();
      final name = _nameFromUserDoc(snapshot.data());
      return name.isEmpty ? null : name;
    } catch (_) {
      return null;
    }
  }

  Future<GithubMetricsModel> _resolveGithub(ProjectModel project) async {
    final cached = project.github;
    if (cached.isFresh() || project.githubUrl.trim().isEmpty) {
      return cached;
    }

    try {
      final fresh = await _github.fetchMetrics(project.githubUrl);
      await _projects.doc(project.id).set({
        'github': fresh.toFirestore(),
      }, SetOptions(merge: true));
      return fresh;
    } catch (_) {
      return cached;
    }
  }

  Future<List<double>> _weeklyViews(String projectId) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final counts = await Future.wait(
      List<Future<int>>.generate(7, (index) {
        final start = today.subtract(Duration(days: 6 - index));
        final end = start.add(const Duration(days: 1));
        return _countViews(projectId, start, end);
      }),
    );
    return counts.map((value) => value.toDouble()).toList(growable: false);
  }

  Future<int> _countViews(
    String projectId,
    DateTime start,
    DateTime end,
  ) async {
    try {
      final snapshot = await _views
          .where('projectId', isEqualTo: projectId)
          .where('createdAt', isGreaterThanOrEqualTo: start)
          .where('createdAt', isLessThan: end)
          .count()
          .get();
      return snapshot.count ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static int _newestFirst(Project a, Project b) {
    final aDate = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final bDate = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final byDate = bDate.compareTo(aDate);
    return byDate != 0 ? byDate : b.id.compareTo(a.id);
  }

  static String _string(Object? value) => value is String ? value.trim() : '';

  static String _two(int value) => value.toString().padLeft(2, '0');
}

class _ViewerRequestFlags {
  const _ViewerRequestFlags({
    required this.pendingIds,
    required this.joinedIds,
  });

  const _ViewerRequestFlags.empty()
    : pendingIds = const {},
      joinedIds = const {};

  final Set<String> pendingIds;
  final Set<String> joinedIds;
}

class _OwnerProfile {
  const _OwnerProfile(this.name, this.responseTime);

  final String name;
  final String responseTime;
}
