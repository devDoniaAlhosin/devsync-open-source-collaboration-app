import 'package:flutter_test/flutter_test.dart';

import 'package:devsync_open_source_collaboration_app/core/error/failures.dart';
import 'package:devsync_open_source_collaboration_app/core/result/result.dart';
import 'package:devsync_open_source_collaboration_app/core/usecase/usecase.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/feedback_record.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/matching_analytics.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/user_profile.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/repositories/feedback_repository.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/repositories/matching_profile_repository.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/usecases/get_matching_analytics_usecase.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/usecases/get_user_feedback_usecase.dart';
import 'package:devsync_open_source_collaboration_app/features/projects/domain/entities/project.dart';
import 'package:devsync_open_source_collaboration_app/features/projects/domain/repositories/projects_repository.dart';
import 'package:devsync_open_source_collaboration_app/features/projects/domain/usecases/get_projects.dart';

class _FakeFeedbackRepository implements FeedbackRepository {
  const _FakeFeedbackRepository(this.result);

  final Result<List<FeedbackRecord>> result;

  @override
  Future<Result<List<FeedbackRecord>>> getUserFeedback() async => result;
}

class _FakeProfileRepository implements MatchingProfileRepository {
  const _FakeProfileRepository(this.result);

  final Result<UserProfile> result;

  @override
  String? get currentUserId => 'current-user';

  @override
  Future<Result<UserProfile>> getProfile() async => result;

  @override
  Future<Result<UserProfile>> updateDeclaredSkills(List<String> skills) async =>
      result;
}

class _FakeProjectsUseCase extends GetProjects {
  _FakeProjectsUseCase(this.result) : super(_UnusedProjectsRepository());

  final Result<List<Project>> result;

  @override
  Future<Result<List<Project>>> call(NoParams params) async => result;
}

class _UnusedProjectsRepository implements ProjectsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

FeedbackRecord _record({
  required String id,
  required String projectId,
  required String action,
  DateTime? timestamp,
}) => FeedbackRecord(
  id: id,
  userId: 'current-user',
  projectId: projectId,
  action: action,
  timestamp: timestamp,
);

Project _project(String id, List<String> skills) => Project(
  id: id,
  title: id,
  description: '',
  githubUrl: 'https://github.com/test/$id',
  techStack: skills,
  requiredContributors: 1,
  viewsCount: 0,
  requestsCount: 0,
  matchPercentage: 0,
  isOwner: false,
);

const _profile = UserProfile(
  uid: 'current-user',
  declaredSkills: ['Flutter', 'Dart'],
  githubLanguages: {},
  publicRepoCount: 0,
  totalContributions: 0,
);

GetMatchingAnalyticsUseCase _useCase({
  required Result<List<FeedbackRecord>> feedback,
  Result<UserProfile> profile = const Success(_profile),
  Result<List<Project>> projects = const Success([]),
}) {
  return GetMatchingAnalyticsUseCase(
    getUserFeedback: GetUserFeedbackUseCase(_FakeFeedbackRepository(feedback)),
    profileRepository: _FakeProfileRepository(profile),
    getProjects: _FakeProjectsUseCase(projects),
  );
}

void main() {
  group('GetMatchingAnalyticsUseCase', () {
    test('returns empty analytics without feedback', () async {
      final result = await _useCase(
        feedback: const Success(<FeedbackRecord>[]),
      )();

      result.fold(
        (failure) => fail('Expected success, got ${failure.message}'),
        (analytics) => expect(analytics, MatchingAnalytics.empty),
      );
    });

    test(
      'aggregates only feedback and authoritative profile/project skills',
      () async {
        final firstDay = DateTime(2026, 12, 1, 10);
        final secondDay = DateTime(2026, 12, 2, 10);
        final result = await _useCase(
          feedback: Success([
            _record(
              id: 'a',
              projectId: 'p1',
              action: 'like',
              timestamp: firstDay,
            ),
            _record(
              id: 'b',
              projectId: 'p2',
              action: 'skip',
              timestamp: firstDay,
            ),
            _record(
              id: 'c',
              projectId: 'p3',
              action: 'like',
              timestamp: secondDay,
            ),
          ]),
          projects: Success([
            _project('p1', const ['Flutter', 'Dart']),
            _project('p2', const ['Go']),
            _project('p3', const ['Flutter', 'Rust']),
          ]),
        )();

        result.fold(
          (failure) => fail('Expected success, got ${failure.message}'),
          (analytics) {
            expect(analytics.ratedCount, 3);
            expect(analytics.positivePercentage, 67);
            expect(analytics.skillsMatchedCount, 2);
            expect(analytics.trendDates, [
              DateTime(2026, 12, 1),
              DateTime(2026, 12, 2),
            ]);
            expect(analytics.trendValues, [50, 100]);
          },
        );
      },
    );

    test(
      'missing timestamps are excluded from trend, not rated count',
      () async {
        final result = await _useCase(
          feedback: Success([
            _record(id: 'a', projectId: 'p1', action: 'like'),
            _record(
              id: 'b',
              projectId: 'p2',
              action: 'skip',
              timestamp: DateTime(2026, 12, 1, 10),
            ),
          ]),
        )();

        result.fold(
          (failure) => fail('Expected success, got ${failure.message}'),
          (analytics) {
            expect(analytics.ratedCount, 2);
            expect(analytics.trendDates, [DateTime(2026, 12, 1)]);
            expect(analytics.trendValues, [0]);
            expect(analytics.hasEnoughTrendData, isFalse);
          },
        );
      },
    );

    test(
      'unavailable profile or project skills do not fabricate the metric',
      () async {
        final result = await _useCase(
          feedback: Success([
            _record(id: 'a', projectId: 'p1', action: 'like'),
          ]),
          profile: const FailureResult(NetworkFailure()),
          projects: const FailureResult(NetworkFailure()),
        )();

        result.fold(
          (failure) =>
              fail('Expected analytics success, got ${failure.message}'),
          (analytics) {
            expect(analytics.ratedCount, 1);
            expect(analytics.positivePercentage, 100);
            expect(analytics.skillsMatchedCount, isNull);
          },
        );
      },
    );

    test('propagates feedback read failures', () async {
      final result = await _useCase(
        feedback: const FailureResult(PermissionFailure()),
      )();

      result.fold(
        (failure) => expect(failure, isA<PermissionFailure>()),
        (_) => fail('Expected feedback read failure'),
      );
    });
  });
}
