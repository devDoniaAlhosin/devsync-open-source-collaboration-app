class GithubScanResult {
  const GithubScanResult({
    required this.username,
    required this.publicRepos,
    required this.languages,
    required this.commitsLastYear,
    this.languagePercents = const {},
    this.bioSuggestion,
    this.activity = const [],
    this.topRepositories = const [],
  });

  final String username;
  final int publicRepos;

  final List<String> languages;

  final Map<String, int> languagePercents;

  final int commitsLastYear;

  /// Prefill for Edit Profile (README or GitHub bio), already truncated.
  final String? bioSuggestion;

  /// Weekly activity grid (weeks × days), intensity 0–4.
  final List<List<int>> activity;

  /// Top public repo URLs / `owner/name` from the scan.
  final List<String> topRepositories;

  int get languageCount => languages.length;

  String get languagesSummary {
    const shown = 3;
    final head = languages.take(shown).join(', ');
    final extra = languages.length - shown;
    return extra > 0 ? '$head +$extra' : head;
  }
}
