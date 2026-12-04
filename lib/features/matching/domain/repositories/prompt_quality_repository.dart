import '../../../../core/result/result.dart';
import '../entities/prompt_quality_metrics.dart';

/// Reads aggregate, developer-authorized prompt-quality metrics.
abstract class PromptQualityRepository {
  Future<Result<PromptQualityMetrics>> getMetrics();
}
