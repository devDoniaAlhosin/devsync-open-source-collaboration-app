import 'package:equatable/equatable.dart';

class PromptQualityVersion extends Equatable {
  const PromptQualityVersion({
    required this.label,
    this.relevance,
    this.likes = 0,
    this.skips = 0,
    this.averageMatchTime,
  }) : assert(relevance == null || (relevance >= 0 && relevance <= 100)),
       assert(likes >= 0),
       assert(skips >= 0);

  final String label;
  /// Null means this version has not received valid feedback yet.
  final double? relevance;
  final int likes;
  final int skips;
  final Duration? averageMatchTime;

  int get ratedCount => likes + skips;
  bool get hasRatings => relevance != null;

  @override
  List<Object?> get props => [label, relevance, likes, skips, averageMatchTime];
}

class PromptQualityMetrics extends Equatable {
  PromptQualityMetrics({
    required List<PromptQualityVersion> versions,
    this.averageMatchTime,
    this.timelyAlertsPercentage,
    this.relevanceTarget = 50,
    this.improvementTarget = 15,
  }) : assert(
         timelyAlertsPercentage == null ||
             (timelyAlertsPercentage >= 0 && timelyAlertsPercentage <= 100),
       ),
       assert(relevanceTarget >= 0 && relevanceTarget <= 100),
       versions = List.unmodifiable(versions);

  final List<PromptQualityVersion> versions;
  final Duration? averageMatchTime;
  final double? timelyAlertsPercentage;
  final double relevanceTarget;
  final double improvementTarget;

  double? get latestRelevance {
    for (final version in versions.reversed) {
      if (version.relevance != null) return version.relevance;
    }
    return null;
  }

  PromptQualityVersion? get latestRatedVersion {
    for (final version in versions.reversed) {
      if (version.hasRatings) return version;
    }
    return null;
  }

  /// Highest-relevance prompt version (for auto-optimize / apply).
  PromptQualityVersion? get bestVersion {
    final rated = versions.where((version) => version.hasRatings).toList();
    if (rated.isEmpty) return null;
    return rated.reduce(
      (a, b) => a.relevance! >= b.relevance! ? a : b,
    );
  }

  double? get improvementPercentage {
    final rated = versions.where((version) => version.hasRatings).toList();
    if (rated.length < 2 || rated.first.relevance == 0) return null;
    return (rated.last.relevance! / rated.first.relevance! - 1) * 100;
  }

  @override
  List<Object?> get props => [
    versions,
    averageMatchTime,
    timelyAlertsPercentage,
    relevanceTarget,
    improvementTarget,
  ];
}
