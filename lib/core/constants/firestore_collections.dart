abstract final class FirestoreCollections {
  static const users = 'users';
  /// One doc per GitHub login (lowercase id) so two DevSync users cannot claim it.
  static const githubClaims = 'githubClaims';
  static const fcmTokens = 'fcmTokens';
  /// Inbox under `users/{uid}/notifications/{id}` (Admin write, owner read).
  static const notifications = 'notifications';
  static const projects = 'projects';
  static const views = 'views';
  /// Liked / saved Heart actions. Doc id = `{uid}_{projectId}`.
  static const matches = 'matches';
  /// Like / skip analytics. Doc id = `{uid}_{projectId}`.
  static const feedbacks = 'feedbacks';
  static const requests = 'requests';
  static const tasks = 'tasks';
}
