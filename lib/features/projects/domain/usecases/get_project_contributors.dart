import '../../../../core/result/result.dart';
import '../../../../core/usecase/usecase.dart';
import '../entities/project_contributor.dart';
import '../repositories/projects_repository.dart';

class GetProjectContributorsParams {
  const GetProjectContributorsParams(this.projectId);

  final String projectId;
}

/// Accepted collaborators for a project the signed-in user owns.
class GetProjectContributors
    extends UseCase<List<ProjectContributor>, GetProjectContributorsParams> {
  GetProjectContributors(this._repository);

  final ProjectsRepository _repository;

  @override
  Future<Result<List<ProjectContributor>>> call(
    GetProjectContributorsParams params,
  ) {
    return _repository.getAcceptedContributors(params.projectId);
  }
}
