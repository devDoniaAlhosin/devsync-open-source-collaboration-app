import 'profile.dart';

/// Public maintainer/contributor profile with connection-gated contact.
class PublicProfileView {
  const PublicProfileView({
    required this.profile,
    required this.isConnected,
    this.contactEmail,
  });

  final Profile profile;

  /// True when viewer and this user have an accepted collaboration request.
  final bool isConnected;

  /// Email for contact — only set when [isConnected] (or viewing yourself).
  final String? contactEmail;

  bool get canContact =>
      isConnected && (contactEmail?.trim().isNotEmpty ?? false);

  bool get hasGithub => profile.hasGithub;
}
