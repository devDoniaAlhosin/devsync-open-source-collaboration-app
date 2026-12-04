import '../../../../core/result/result.dart';
import '../../../matching/domain/entities/github_scan_result.dart';
import '../entities/profile.dart';
import '../entities/public_profile_view.dart';

abstract class ProfileRepository {
  Future<Result<Profile>> getProfile();

  /// Public profile for [uid]. Email only when an accepted connection exists.
  Future<Result<PublicProfileView>> getPublicProfile(
    String uid, {
    String fallbackName = 'Developer',
  });

  Future<Result<Profile>> updateProfile({
    required String bio,
    required List<String> skills,
  });

  Future<Result<GithubScanResult>> scanGithub(String username);

  Future<Result<Profile>> saveGithubScan({
    required String githubUsername,
    required int repos,
    required int commits,
    required List<LanguageShare> languages,
    String? bioSuggestion,
    List<List<int>> activity = const [],
    List<String> topRepositories = const [],
  });
}
