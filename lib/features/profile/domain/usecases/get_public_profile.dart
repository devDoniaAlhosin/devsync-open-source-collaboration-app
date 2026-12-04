import '../../../../core/result/result.dart';
import '../../../../core/usecase/usecase.dart';
import '../entities/public_profile_view.dart';
import '../repositories/profile_repository.dart';

class GetPublicProfileParams {
  const GetPublicProfileParams({
    required this.uid,
    this.fallbackName = 'Developer',
  });

  final String uid;
  final String fallbackName;
}

class GetPublicProfile extends UseCase<PublicProfileView, GetPublicProfileParams> {
  GetPublicProfile(this._repository);

  final ProfileRepository _repository;

  @override
  Future<Result<PublicProfileView>> call(GetPublicProfileParams params) {
    return _repository.getPublicProfile(
      params.uid,
      fallbackName: params.fallbackName,
    );
  }
}
