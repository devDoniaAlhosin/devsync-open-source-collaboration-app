import '../../../../core/result/result.dart';
import '../entities/prompt_quality_metrics.dart';
import '../repositories/prompt_quality_repository.dart';

class GetPromptQualityMetrics {
  const GetPromptQualityMetrics(this._repository);

  final PromptQualityRepository _repository;

  Future<Result<PromptQualityMetrics>> call() => _repository.getMetrics();
}
