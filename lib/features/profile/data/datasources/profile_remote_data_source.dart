import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/constants/firestore_collections.dart';
import '../../domain/entities/profile.dart';
import '../models/profile_model.dart';

class NotSignedInException implements Exception {
  const NotSignedInException();
}

class GithubAlreadyClaimedException implements Exception {
  const GithubAlreadyClaimedException();
}

/// Raw public profile + contact fields from `users/{uid}` (before privacy filter).
class RemotePublicProfileDoc {
  const RemotePublicProfileDoc({
    required this.profile,
    this.email,
  });

  final Profile profile;
  final String? email;
}

class ProfileRemoteDataSource {
  ProfileRemoteDataSource({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
  }) : _auth = auth,
       _firestore = firestore;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _firestore.collection(FirestoreCollections.users).doc(uid);

  DocumentReference<Map<String, dynamic>> _claimDoc(String loginLower) =>
      _firestore.collection(FirestoreCollections.githubClaims).doc(loginLower);

  User _requireUser() {
    final user = _auth.currentUser;
    if (user == null) throw const NotSignedInException();
    return user;
  }

  static String normalizeGithubLogin(String login) => login.trim().toLowerCase();

  /// Returns another user's uid if [login] is already claimed, else null.
  Future<String?> findOtherGithubClaimOwner(String login) async {
    final user = _requireUser();
    final key = normalizeGithubLogin(login);
    if (key.isEmpty) return null;

    final claim = await _claimDoc(key).get();
    if (!claim.exists) return null;
    final owner = claim.data()?['uid'] as String?;
    if (owner == null || owner.isEmpty || owner == user.uid) return null;
    return owner;
  }

  /// Backfills [githubClaims] when this user already has GitHub on their profile.
  Future<void> ensureGithubClaimForProfile(Profile profile) async {
    if (!profile.hasGithub) return;
    final login = profile.githubUsername.trim();
    if (login.isEmpty) return;
    try {
      await claimGithubLogin(login);
    } on GithubAlreadyClaimedException {
      // Another uid owns it — leave profile as-is; connect flow will block changes.
    } catch (_) {
      // Offline / rules — connect still enforces on next successful claim.
    }
  }

  /// Reserves [login] for the signed-in user. Throws if another uid owns it.
  Future<void> claimGithubLogin(String login) async {
    final user = _requireUser();
    final trimmed = login.trim();
    final key = normalizeGithubLogin(trimmed);
    if (key.isEmpty) return;

    final other = await findOtherGithubClaimOwner(trimmed);
    if (other != null) {
      throw const GithubAlreadyClaimedException();
    }

    final ref = _claimDoc(key);
    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (snap.exists) {
        final owner = snap.data()?['uid'] as String?;
        if (owner != null && owner.isNotEmpty && owner != user.uid) {
          throw const GithubAlreadyClaimedException();
        }
      }
      tx.set(ref, {
        'uid': user.uid,
        'login': trimmed,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<Profile> fetch() async {
    final user = _requireUser();
    final fallbackName = (user.displayName ?? '').trim().isNotEmpty
        ? user.displayName!.trim()
        : (user.email?.split('@').first ?? 'Developer');
    final doc = await fetchPublicDoc(user.uid, fallbackName: fallbackName);
    await ensureGithubClaimForProfile(doc.profile);
    return doc.profile;
  }

  /// Public profile + email for any signed-in viewer. Does not claim GitHub.
  Future<RemotePublicProfileDoc> fetchPublicDoc(
    String uid, {
    String fallbackName = 'Developer',
  }) async {
    _requireUser();
    final trimmed = uid.trim();
    if (trimmed.isEmpty) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'invalid-argument',
        message: 'User id is required.',
      );
    }

    final snap = await _doc(trimmed).get().timeout(
      const Duration(seconds: 10),
      onTimeout: () => throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'No connection. Check your internet and try again.',
      ),
    );

    final nameFallback = fallbackName.trim().isEmpty
        ? 'Developer'
        : fallbackName.trim();

    if (!snap.exists) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'not-found',
        message: 'Profile not found',
      );
    }

    final data = snap.data();
    if (data == null) {
      return RemotePublicProfileDoc(profile: Profile.empty(name: nameFallback));
    }

    final email = (data['email'] as String?)?.trim();
    final profileMap = data['profile'];
    if (profileMap is! Map) {
      final topName = (data['displayName'] as String?)?.trim();
      return RemotePublicProfileDoc(
        profile: Profile.empty(
          name: (topName != null && topName.isNotEmpty)
              ? topName
              : nameFallback,
        ),
        email: (email != null && email.isNotEmpty) ? email : null,
      );
    }

    return RemotePublicProfileDoc(
      profile: ProfileModel.fromMap(
        Map<String, dynamic>.from(profileMap),
        fallbackName: nameFallback,
      ),
      email: (email != null && email.isNotEmpty) ? email : null,
    );
  }

  /// True when [otherUid] and the signed-in user share an accepted request.
  Future<bool> hasAcceptedConnectionWith(String otherUid) async {
    final me = _requireUser().uid;
    final other = otherUid.trim();
    if (other.isEmpty) return false;
    if (me == other) return true;

    final requests = _firestore.collection(FirestoreCollections.requests);

    final sent = await requests.where('senderId', isEqualTo: me).get();
    for (final doc in sent.docs) {
      final data = doc.data();
      if (data['status'] == 'accepted' &&
          (data['ownerId'] as String?)?.trim() == other) {
        return true;
      }
    }

    final received = await requests.where('ownerId', isEqualTo: me).get();
    for (final doc in received.docs) {
      final data = doc.data();
      if (data['status'] == 'accepted' &&
          (data['senderId'] as String?)?.trim() == other) {
        return true;
      }
    }

    return false;
  }

  Future<Profile> save(Profile profile) async {
    final user = _requireUser();
    final githubLogin = profile.githubUsername.trim();
    // Canonical skills live under profile.skills; mirror top-level for matching.
    await _doc(user.uid)
        .set({
          'profile': ProfileModel.toMap(profile),
          'skills': profile.skills,
          'declaredSkills': profile.skills,
          if (githubLogin.isNotEmpty) 'githubLogin': githubLogin,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true))
        .timeout(
          const Duration(seconds: 10),
          onTimeout: () => throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unavailable',
            message: 'No connection. Check your internet and try again.',
          ),
        );
    return profile;
  }
}
