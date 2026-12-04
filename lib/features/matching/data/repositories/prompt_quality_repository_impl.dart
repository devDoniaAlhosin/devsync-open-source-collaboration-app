import '../../../../core/error/failures.dart';
import '../../../../core/result/result.dart';
import '../../domain/entities/prompt_quality_metrics.dart';
import '../../domain/repositories/prompt_quality_repository.dart';
import '../datasources/prompt_quality_remote_data_source.dart';

class PromptQualityRepositoryImpl implements PromptQualityRepository {
  const PromptQualityRepositoryImpl({
    required PromptQualityRemoteDataSource remoteDataSource,
  }) : _remoteDataSource = remoteDataSource;

  final PromptQualityRemoteDataSource _remoteDataSource;

  @override
  Future<Result<PromptQualityMetrics>> getMetrics() async {
    try {
      return Success(await _remoteDataSource.getMetrics());
    } on PromptQualityApiException catch (error) {
      return switch (error.statusCode) {
        401 => FailureResult(AuthFailure(error.message)),
        403 => FailureResult(PermissionFailure(error.message)),
        408 => FailureResult(NetworkFailure(error.message)),
        _ => FailureResult(UnexpectedFailure(error.message)),
      };
    }
  }
}
