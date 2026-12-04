import '../../domain/entities/prompt_quality_metrics.dart';

class PromptQualityMetricsModel {
  const PromptQualityMetricsModel._();

  static PromptQualityMetrics fromJson(Map<String, dynamic> json) {
    final rawVersions = json['versions'];
    if (rawVersions is! List) {
      throw const FormatException('Prompt quality versions are missing.');
    }

    final versions = <PromptQualityVersion>[];
    for (final rawVersion in rawVersions) {
      if (rawVersion is! Map<String, dynamic>) {
        throw const FormatException('Prompt quality version is invalid.');
      }
      versions.add(_versionFromJson(rawVersion));
    }

    return PromptQualityMetrics(
      versions: versions,
      averageMatchTime: _durationFromMilliseconds(
        json['averageGenerationDurationMs'],
      ),
    );
  }

  static PromptQualityVersion _versionFromJson(Map<String, dynamic> json) {
    final label = json['label'];
    final likes = json['likes'];
    final skips = json['skips'];
    final positiveRate = json['positiveRate'];
    if (label is! String ||
        label.trim().isEmpty ||
        likes is! int ||
        likes < 0 ||
        skips is! int ||
        skips < 0 ||
        (positiveRate != null &&
            (positiveRate is! num ||
                !positiveRate.isFinite ||
                positiveRate < 0 ||
                positiveRate > 100))) {
      throw const FormatException('Prompt quality version is invalid.');
    }

    final ratedCount = json['ratedCount'];
    if (ratedCount != null && ratedCount is! int) {
      throw const FormatException('Prompt quality rating count is invalid.');
    }
    if (ratedCount is int && ratedCount != likes + skips) {
      throw const FormatException('Prompt quality rating count is inconsistent.');
    }
    if (positiveRate == null && likes + skips != 0) {
      throw const FormatException('Prompt quality rate is missing.');
    }
    if (positiveRate != null && likes + skips == 0) {
      throw const FormatException('Prompt quality rate has no ratings.');
    }

    return PromptQualityVersion(
      label: label.trim(),
      relevance: (positiveRate as num?)?.toDouble(),
      likes: likes,
      skips: skips,
      averageMatchTime: _durationFromMilliseconds(
        json['averageGenerationDurationMs'],
      ),
    );
  }

  static Duration? _durationFromMilliseconds(Object? value) {
    if (value == null) return null;
    if (value is! int || value < 0) {
      throw const FormatException('Prompt quality duration is invalid.');
    }
    return Duration(milliseconds: value);
  }
}
