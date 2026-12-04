import 'dart:math';

class LanguageShare {
  const LanguageShare({
    required this.name,
    required this.percent,
    required this.colorArgb,
  });

  final String name;
  final int percent;

  final int colorArgb;
}

class Profile {
  const Profile({
    required this.name,
    required this.githubUrl,
    this.completion = 0,
    required this.bio,
    required this.repos,
    required this.commits,
    required this.languageCount,
    required this.activity,
    required this.languages,
    required this.skills,
    this.suggestedSkills = const [],
    this.topRepositories = const [],
  });

  factory Profile.empty({required String name}) {
    return Profile(
      name: name,
      githubUrl: '',
      bio: '',
      repos: 0,
      commits: 0,
      languageCount: 0,
      activity: List.generate(weeks, (_) => List.filled(days, 0)),
      languages: const [],
      skills: const [],
    );
  }

  /// Default “Last 20 weeks” window shown on the profile heatmap.
  static const int weeks = 20;

  /// Max weeks kept from GitHub’s contribution calendar (~1 year).
  static const int maxWeeks = 52;
  static const int days = 7;

  final String name;
  final String githubUrl;
  final int completion;
  final String bio;
  final int repos;
  final int commits;
  final int languageCount;

  final List<List<int>> activity;
  final List<LanguageShare> languages;
  final List<String> skills;
  final List<String> suggestedSkills;
  final List<String> topRepositories;

  bool get hasGithub => githubUrl.trim().isNotEmpty;

  /// True until Edit profile has been saved at least once (bio required there).
  bool get needsOnboarding => bio.trim().isEmpty;

  /// Derived from filled fields — not stored in Firestore.
  int get completionScore {
    var score = 0;
    if (name.trim().isNotEmpty) score += 15;
    if (hasGithub) score += 25;
    if (bio.trim().isNotEmpty) score += 25;
    if (skills.isNotEmpty) score += 20;
    if (languages.isNotEmpty || repos > 0) score += 15;
    return score;
  }

  String get githubUsername {
    final parts = githubUrl
        .split('/')
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.isEmpty ? githubUrl : parts.last;
  }

  Profile copyWith({
    String? name,
    String? githubUrl,
    String? bio,
    int? repos,
    int? commits,
    int? languageCount,
    List<List<int>>? activity,
    List<LanguageShare>? languages,
    List<String>? skills,
    List<String>? suggestedSkills,
    List<String>? topRepositories,
  }) {
    return Profile(
      name: name ?? this.name,
      githubUrl: githubUrl ?? this.githubUrl,
      bio: bio ?? this.bio,
      repos: repos ?? this.repos,
      commits: commits ?? this.commits,
      languageCount: languageCount ?? this.languageCount,
      activity: activity ?? this.activity,
      languages: languages ?? this.languages,
      skills: skills ?? this.skills,
      suggestedSkills: suggestedSkills ?? this.suggestedSkills,
      topRepositories: topRepositories ?? this.topRepositories,
    );
  }

  factory Profile.sample() {
    final rnd = Random(7);
    final activity = List.generate(
      weeks,
      (_) => List.generate(days, (_) {
        final r = rnd.nextDouble();
        if (r < 0.45) return 0;
        if (r < 0.65) return 1;
        if (r < 0.82) return 2;
        if (r < 0.93) return 3;
        return 4;
      }),
    );

    return Profile(
      name: 'Nour Hassan',
      githubUrl: 'github.com/nour-dev',
      bio:
          'Final-year student. I like Flutter animation and shipping small apps.',
      repos: 18,
      commits: 940,
      languageCount: 5,
      activity: activity,
      languages: const [
        LanguageShare(name: 'Dart', percent: 72, colorArgb: 0xFF2EE0C8),
        LanguageShare(name: 'Python', percent: 18, colorArgb: 0xFF8FBFB4),
        LanguageShare(name: 'JS', percent: 10, colorArgb: 0xFF3E5A57),
      ],
      skills: const ['Flutter', 'Firebase', 'Animation'],
    );
  }
}

typedef ProfileData = Profile;
