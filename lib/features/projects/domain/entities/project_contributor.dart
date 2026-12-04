/// Accepted collaborator on a DevSync project (from requests).
class ProjectContributor {
  const ProjectContributor({
    required this.userId,
    required this.displayName,
    required this.initials,
    this.skills = const [],
    this.matchPercent = 0,
  });

  final String userId;
  final String displayName;
  final String initials;
  final List<String> skills;
  final int matchPercent;
}
