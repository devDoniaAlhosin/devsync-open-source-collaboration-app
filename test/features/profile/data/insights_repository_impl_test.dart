import 'package:devsync_open_source_collaboration_app/core/result/result.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/data/datasources/insights_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/data/datasources/profile_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/data/repositories/insights_repository_impl.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/domain/entities/profile.dart';
import 'package:devsync_open_source_collaboration_app/features/projects/data/datasources/projects_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/projects/domain/entities/project.dart';
import 'package:devsync_open_source_collaboration_app/features/requests/data/datasources/requests_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/requests/domain/entities/collaboration_request.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeProfileRemote extends Fake implements ProfileRemoteDataSource {
  _FakeProfileRemote(this.profile);

  final Profile profile;

  @override
  Future<Profile> fetch() async => profile;
}

class _FakeInsightsRemote extends Fake implements InsightsRemoteDataSource {
  @override
  Future<List<GithubEvent>> fetchEvents(String username) async => const [];

  @override
  Future<GithubPeriodCounts> fetchCounts(String username, DateTime since) async {
    return const GithubPeriodCounts(prsMerged: 1, commits: 2, reviews: 3);
  }
}

class _FakeRequestsRemote extends Fake implements RequestsRemoteDataSource {
  _FakeRequestsRemote(this.items);

  final List<RequestItem> items;

  @override
  Future<List<RequestItem>> fetchRequests() async => items;
}

class _FakeProjectsRemote extends Fake implements ProjectsRemoteDataSource {
  _FakeProjectsRemote(this.projects);

  final List<Project> projects;

  @override
  Future<List<Project>> fetchProjects() async => projects;
}

RequestItem _req({
  required RequestType type,
  required RequestStatus status,
  String projectId = 'p1',
}) {
  return RequestItem(
    projectId: projectId,
    initials: 'AB',
    title: 't',
    subtitle: 's',
    status: status,
    type: type,
  );
}

void main() {
  test('loads DevSync activity without requiring GitHub', () async {
    final repo = InsightsRepositoryImpl(
      profileRemoteDataSource: _FakeProfileRemote(Profile.empty(name: 'Nour')),
      insightsRemoteDataSource: _FakeInsightsRemote(),
      requestsRemoteDataSource: _FakeRequestsRemote([
        _req(type: RequestType.sent, status: RequestStatus.pending),
        _req(
          type: RequestType.received,
          status: RequestStatus.accepted,
          projectId: 'p2',
        ),
      ]),
      projectsRemoteDataSource: _FakeProjectsRemote(const []),
    );

    final result = await repo.getInsights();

    expect(result, isA<Success>());
    final data = (result as Success).data;
    expect(data.hasGithub, isFalse);
    expect(data.app.requestsSent, 1);
    expect(data.app.requestsReceived, 1);
    expect(data.app.requestsAccepted, 1);
    expect(data.app.requestsPending, 1);
    expect(data.app.connections, 1);
  });

  test('builds GitHub stats when GitHub is connected', () async {
    final profile = Profile.empty(name: 'Nour').copyWith(
      githubUrl: 'https://github.com/nour',
    );
    final repo = InsightsRepositoryImpl(
      profileRemoteDataSource: _FakeProfileRemote(profile),
      insightsRemoteDataSource: _FakeInsightsRemote(),
      requestsRemoteDataSource: _FakeRequestsRemote(const []),
      projectsRemoteDataSource: _FakeProjectsRemote(const []),
      now: () => DateTime.utc(2026, 11, 27),
    );

    final result = await repo.getInsights();

    expect(result, isA<Success>());
    final data = (result as Success).data;
    expect(data.hasGithub, isTrue);
    expect(data.summaryPrs, 1);
    expect(data.summaryCommits, 2);
  });
}
