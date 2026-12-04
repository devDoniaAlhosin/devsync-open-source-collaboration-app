import 'package:devsync_open_source_collaboration_app/features/profile/data/datasources/insights_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/data/datasources/profile_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/data/exceptions/github_profile_exceptions.dart';
import 'package:devsync_open_source_collaboration_app/features/profile/data/models/insights_data.dart';
import 'package:devsync_open_source_collaboration_app/features/projects/data/datasources/projects_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/requests/data/datasources/requests_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/requests/domain/entities/collaboration_request.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/result/result.dart';
import '../../domain/repositories/insights_repository.dart';

class InsightsRepositoryImpl implements InsightsRepository {
  InsightsRepositoryImpl({
    required ProfileRemoteDataSource profileRemoteDataSource,
    required InsightsRemoteDataSource insightsRemoteDataSource,
    required RequestsRemoteDataSource requestsRemoteDataSource,
    required ProjectsRemoteDataSource projectsRemoteDataSource,
    DateTime Function()? now,
  }) : _profile = profileRemoteDataSource,
       _insights = insightsRemoteDataSource,
       _requests = requestsRemoteDataSource,
       _projects = projectsRemoteDataSource,
       _now = now ?? DateTime.now;

  final ProfileRemoteDataSource _profile;
  final InsightsRemoteDataSource _insights;
  final RequestsRemoteDataSource _requests;
  final ProjectsRemoteDataSource _projects;
  final DateTime Function() _now;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Future<Result<InsightsData>> getInsights() async {
    try {
      final app = await _loadAppActivity();
      final profile = await _profile.fetch();
      final hasGithub = profile.hasGithub;

      Map<InsightsPeriod, PeriodStats> stats = {};
      var summaryPrs = 0;
      var summaryCommits = 0;
      var summaryProjects = 0;

      if (hasGithub) {
        try {
          final github = await _loadGithub(profile.githubUsername);
          stats = github.stats;
          summaryPrs = github.summaryPrs;
          summaryCommits = github.summaryCommits;
          summaryProjects = github.summaryProjects;
        } catch (_) {
          // Keep DevSync stats; GitHub section shows empty / retry later.
        }
      }

      return Success(
        InsightsData(
          app: app,
          hasGithub: hasGithub,
          summaryPrs: summaryPrs,
          summaryCommits: summaryCommits,
          summaryProjects: summaryProjects,
          stats: stats,
          milestones: _milestones(app: app, hasGithub: hasGithub, prs: summaryPrs),
        ),
      );
    } catch (e) {
      return FailureResult(_mapError(e));
    }
  }

  Future<DevSyncActivity> _loadAppActivity() async {
    final requests = await _requests.fetchRequests();
    final projects = await _projects.fetchProjects();

    var sent = 0;
    var received = 0;
    var accepted = 0;
    var pending = 0;
    final connectedProjects = <String>{};

    for (final r in requests) {
      if (r.isSent) sent++;
      if (r.isReceived) received++;
      if (r.isPending) pending++;
      if (r.status == RequestStatus.accepted) {
        accepted++;
        final id = r.projectId.trim();
        if (id.isNotEmpty) connectedProjects.add(id);
      }
    }

    final owned = projects.where((p) => p.isOwner).length;

    return DevSyncActivity(
      requestsSent: sent,
      requestsReceived: received,
      requestsAccepted: accepted,
      requestsPending: pending,
      projectsOwned: owned,
      connections: connectedProjects.length,
    );
  }

  Future<
    ({
      Map<InsightsPeriod, PeriodStats> stats,
      int summaryPrs,
      int summaryCommits,
      int summaryProjects,
    })
  >
  _loadGithub(String username) async {
    final now = _now().toUtc();
    final events = await _insights.fetchEvents(username);
    final stats = <InsightsPeriod, PeriodStats>{};

    for (final period in InsightsPeriod.values) {
      final since = now.subtract(Duration(days: _days(period)));
      final counts = await _insights.fetchCounts(username, since);
      stats[period] = PeriodStats(
        prsMerged: counts.prsMerged,
        commits: counts.commits,
        reviews: counts.reviews,
        activeProjects: _activeProjects(events, since),
        bars: _bars(period, events, now),
      );
    }

    final last90 = stats[InsightsPeriod.days90]!;
    return (
      stats: stats,
      summaryPrs: last90.prsMerged,
      summaryCommits: last90.commits,
      summaryProjects: last90.activeProjects,
    );
  }

  List<Milestone> _milestones({
    required DevSyncActivity app,
    required bool hasGithub,
    required int prs,
  }) {
    return [
      Milestone(
        title: 'First collaboration request',
        subtitle: 'You reached out to join a project',
        achieved: app.requestsSent > 0,
        number: 1,
      ),
      Milestone(
        title: 'Connected collaborator',
        subtitle: 'An accepted join on either side',
        achieved: app.connections > 0,
        number: 2,
      ),
      Milestone(
        title: 'Project publisher',
        subtitle: 'You listed a project on DevSync',
        achieved: app.projectsOwned > 0,
        number: 3,
      ),
      Milestone(
        title: 'GitHub linked',
        subtitle: 'Public activity powers matching',
        achieved: hasGithub,
        number: 4,
      ),
      Milestone(
        title: 'Open-source contributor',
        subtitle: 'Merged a public pull request',
        achieved: prs > 0,
        number: 5,
      ),
    ];
  }

  int _days(InsightsPeriod period) => switch (period) {
    InsightsPeriod.days7 => 7,
    InsightsPeriod.days30 => 30,
    InsightsPeriod.days90 => 90,
  };

  int _bucketCount(InsightsPeriod period) => switch (period) {
    InsightsPeriod.days7 => 7,
    InsightsPeriod.days30 => 4,
    InsightsPeriod.days90 => 12,
  };

  int _activeProjects(List<GithubEvent> events, DateTime since) {
    return {
      for (final e in events)
        if (!e.createdAt.isBefore(since)) e.repo,
    }.length;
  }

  List<BarPoint> _bars(
    InsightsPeriod period,
    List<GithubEvent> events,
    DateTime now,
  ) {
    final today = DateTime.utc(now.year, now.month, now.day);
    final span = _days(period);
    final buckets = _bucketCount(period);
    final counts = List<int>.filled(buckets, 0);

    for (final e in events) {
      final day = DateTime.utc(
        e.createdAt.year,
        e.createdAt.month,
        e.createdAt.day,
      );
      final daysAgo = today.difference(day).inDays;
      if (daysAgo < 0 || daysAgo >= span) continue;
      final fromEnd = daysAgo * buckets ~/ span;
      counts[buckets - 1 - fromEnd]++;
    }

    return [
      for (var i = 0; i < buckets; i++)
        BarPoint(_label(period, i, buckets, today), counts[i]),
    ];
  }

  String _label(InsightsPeriod period, int index, int buckets, DateTime today) {
    if (period == InsightsPeriod.days7) {
      final day = today.subtract(Duration(days: buckets - 1 - index));
      return _weekdays[day.weekday - 1];
    }
    return 'W${index + 1}';
  }

  Failure _mapError(Object e) {
    if (e is NotSignedInException) {
      return const AuthFailure('Please sign in again');
    }
    if (e is GithubUserNotFoundException) {
      return const NotFoundFailure('GitHub user not found');
    }
    if (e is GithubProfileNetworkException) {
      return const NetworkFailure();
    }
    if (e is GithubProfileException) {
      return const UnexpectedFailure(
        'Could not load your GitHub activity. '
        'If this keeps happening, wait a minute and retry.',
      );
    }
    if (e is FirebaseException) {
      switch (e.code) {
        case 'permission-denied':
          return const PermissionFailure();
        case 'unavailable':
        case 'deadline-exceeded':
        case 'network-request-failed':
          return const NetworkFailure();
      }
    }
    if (e is StateError) {
      return const AuthFailure('Please sign in again');
    }
    return const UnexpectedFailure();
  }
}
