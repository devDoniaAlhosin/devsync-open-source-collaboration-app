import 'dart:async';

import 'package:devsync_open_source_collaboration_app/core/error/failures.dart'
    show PermissionFailure;
import 'package:devsync_open_source_collaboration_app/core/result/result.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/datasources/liked_matches_local_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/datasources/matching_local_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/datasources/matching_remote_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/models/match_item_model.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/models/match_request_model.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/models/match_response_model.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/repositories/matching_repository_impl.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/matching_priority.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/feedback_record.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/match_feedback_action.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/user_profile.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/failures/matching_failures.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/repositories/feedback_repository.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/repositories/matching_feedback_repository.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/repositories/matching_profile_repository.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/usecases/get_matching_analytics_usecase.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/usecases/get_ranked_matches_usecase.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/usecases/save_match_feedback.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/usecases/get_user_feedback_usecase.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/presentation/cubit/matching_cubit.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/presentation/screens/ai_analytics_screen.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/presentation/screens/match_feed_screen.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/presentation/widgets/draggable_match_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _testProfile = UserProfile(
  uid: 'test-uid-001',
  declaredSkills: ['Flutter', 'Dart'],
  githubLanguages: {'Dart': 80, 'Python': 20},
  publicRepoCount: 14,
  totalContributions: 200,
);

/// Test-only stub that mirrors the original MockMatchingRemoteDataSource sample
/// data. The production code no longer ships a mock implementation.
class _DefaultRemoteDataSource implements MatchingRemoteDataSource {
  @override
  Future<MatchResponseModel> getMatches(MatchRequestModel request) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    return const MatchResponseModel(
      promptVersion: 'v1-sample',
      matches: [
        MatchItemModel(
          projectId: 'sample-1',
          projectName: 'flutter/packages',
          description:
              'A collection of useful packages maintained by the Flutter team.',
          githubUrl: 'https://github.com/flutter/packages',
          neededSkills: ['Flutter', 'Dart', 'CI/CD'],
          score: 92,
          reason:
              'Strong Dart and Flutter activity with CI contributions matching project needs.',
        ),
        MatchItemModel(
          projectId: 'sample-2',
          projectName: 'appwrite/appwrite',
          description:
              'Open-source backend server for web, mobile, and Flutter developers.',
          githubUrl: 'https://github.com/appwrite/appwrite',
          neededSkills: ['Flutter', 'REST APIs', 'Docker'],
          score: 78,
          reason:
              'Flutter SDK experience aligns well; REST API skills are a bonus.',
        ),
        MatchItemModel(
          projectId: 'sample-3',
          projectName: 'pocketbase/pocketbase',
          description:
              'Open-source backend in a single file — real-time DB, auth, file storage.',
          githubUrl: 'https://github.com/pocketbase/pocketbase',
          neededSkills: ['Go', 'SQLite', 'REST APIs'],
          score: 55,
          reason:
              'REST API overlap; Go is a growth opportunity given your backend interest.',
        ),
      ],
    );
  }

  @override
  void close() {}
}

class _FailingRemoteDataSource implements MatchingRemoteDataSource {
  _FailingRemoteDataSource([this.failure]);
  final MatchingFailure? failure;

  @override
  Future<MatchResponseModel> getMatches(MatchRequestModel request) async {
    throw failure ?? const NetworkFailure();
  }

  @override
  void close() {}
}

class _CountingRemoteDataSource implements MatchingRemoteDataSource {
  _CountingRemoteDataSource(this.response);
  MatchResponseModel response;
  int callCount = 0;
  List<MatchRequestModel> requests = [];

  @override
  Future<MatchResponseModel> getMatches(MatchRequestModel request) async {
    callCount++;
    requests.add(request);
    return response;
  }

  @override
  void close() {}
}

class _ControlledFeedbackRepository implements FeedbackRepository {
  _ControlledFeedbackRepository(this.result);

  final Future<Result<List<FeedbackRecord>>> result;

  @override
  Future<Result<List<FeedbackRecord>>> getUserFeedback() => result;
}

class _MutableFeedbackRepository implements FeedbackRepository {
  final List<FeedbackRecord> records = [];
  int calls = 0;

  @override
  Future<Result<List<FeedbackRecord>>> getUserFeedback() async {
    calls++;
    return Success(List<FeedbackRecord>.unmodifiable(records));
  }
}

class _TestMatchingProfileRepository implements MatchingProfileRepository {
  @override
  String? get currentUserId => _testProfile.uid;

  @override
  Future<Result<UserProfile>> getProfile() async => const Success(_testProfile);

  @override
  Future<Result<UserProfile>> updateDeclaredSkills(List<String> skills) async =>
      const Success(_testProfile);
}

class _FailingMatchingFeedbackRepository implements MatchingFeedbackRepository {
  int clearCalls = 0;

  @override
  Future<Result<MatchFeedbackAction?>> saveFeedback({
    required String projectId,
    required MatchFeedbackAction action,
    String? promptVersion,
  }) async => const FailureResult(PermissionFailure());

  @override
  Future<Result<void>> clearFeedback({required String projectId}) async {
    clearCalls++;
    return const Success(null);
  }
}

class _SuccessfulMatchingFeedbackRepository
    implements MatchingFeedbackRepository {
  @override
  Future<Result<MatchFeedbackAction?>> saveFeedback({
    required String projectId,
    required MatchFeedbackAction action,
    String? promptVersion,
  }) async => const Success(null);

  @override
  Future<Result<void>> clearFeedback({required String projectId}) async =>
      const Success(null);
}

MatchingCubit _buildCubit({
  MatchingRemoteDataSource? remoteDataSource,
  UserProfile? profile,
  LikedMatchesDataSource? likedMatchesDataSource,
  GetMatchingAnalyticsUseCase? getMatchingAnalyticsUseCase,
  SaveMatchFeedback? saveMatchFeedback,
}) {
  final repository = MatchingRepositoryImpl(
    remoteDataSource: remoteDataSource ?? _DefaultRemoteDataSource(),
    localDataSource: InMemoryMatchingLocalDataSource(),
  );
  return MatchingCubit(
    repository: repository,
    likedMatchesDataSource:
        likedMatchesDataSource ?? InMemoryLikedMatchesDataSource(),
    getRankedMatchesUseCase: GetRankedMatchesUseCase(repository),
    profile: profile ?? _testProfile,
    getMatchingAnalyticsUseCase: getMatchingAnalyticsUseCase,
    saveMatchFeedback:
        saveMatchFeedback ??
        SaveMatchFeedback(_SuccessfulMatchingFeedbackRepository()),
  );
}

void main() {
  group('MatchingCubit Clean Architecture & State Management', () {
    late MatchingCubit cubit;

    setUp(() {
      cubit = _buildCubit();
    });

    tearDown(() async {
      await cubit.close();
    });

    test('initial state has empty matches and no error', () {
      expect(cubit.state.matches, isEmpty);
      expect(cubit.state.errorMessage, isNull);
      expect(cubit.state.isLoading, isTrue);
      expect(cubit.state.viewMode, MatchingViewMode.deck);
    });

    test('loadInitialData populates matches from mock data source', () async {
      expect(cubit.state.matches, isEmpty);
      await cubit.loadInitialData();

      // MockMatchingRemoteDataSource returns 3 items sorted descending by score
      expect(cubit.state.matches.length, 3);
      expect(
        cubit.state.matches.first.score,
        greaterThanOrEqualTo(cubit.state.matches.last.score),
      );
      expect(cubit.state.promptVersion, 'v1-sample');
      expect(cubit.state.errorMessage, isNull);
    });

    test('matches are ranked highest score first', () async {
      await cubit.loadInitialData();
      final scores = cubit.state.matches.map((m) => m.score).toList();
      for (var i = 0; i < scores.length - 1; i++) {
        expect(scores[i], greaterThanOrEqualTo(scores[i + 1]));
      }
    });

    test('generateMatches creates prompt-based recommendations', () async {
      await cubit.loadInitialData();
      cubit.updatePrompt('beginner-friendly testing tasks');
      await cubit.generateMatches();

      expect(cubit.state.matches, isNotEmpty);
      expect(cubit.state.isGenerating, isFalse);
    });

    test('toggleTag updates active tags', () {
      // Default preferences start with no selected tags
      cubit.toggleTag('Flutter UI');
      expect(
        cubit.state.preferences.selectedTags.contains('Flutter UI'),
        isTrue,
      );
      cubit.toggleTag('Flutter UI');
      expect(
        cubit.state.preferences.selectedTags.contains('Flutter UI'),
        isFalse,
      );
      cubit.toggleTag('Flutter UI');
      expect(
        cubit.state.preferences.selectedTags.contains('Flutter UI'),
        isTrue,
      );
    });

    test('refinePromptWithPriority sets template prompt and priority', () {
      cubit.refinePromptWithPriority(MatchingPriority.beginnerFriendly);

      expect(
        cubit.state.preferences.priority,
        MatchingPriority.beginnerFriendly,
      );
      expect(cubit.state.preferences.prompt, contains('beginner'));
    });

    test('deck actions and undo work correctly', () async {
      await cubit.loadInitialData();
      cubit.setViewMode(MatchingViewMode.deck);
      final firstMatch = cubit.state.currentDeckMatch!;
      expect(cubit.state.canUndo, isFalse);

      await cubit.performDeckAction(firstMatch, MatchSwipeAction.request);
      expect(cubit.state.canUndo, isTrue);
      expect(cubit.state.currentDeckIndex, 1);

      await cubit.undoLastDeckAction();
      expect(cubit.state.canUndo, isFalse);
      expect(cubit.state.currentDeckIndex, 0);
    });

    test(
      'feedback write failures are surfaced without blocking the deck',
      () async {
        final feedbackRepository = _FailingMatchingFeedbackRepository();
        final feedbackCubit = _buildCubit(
          saveMatchFeedback: SaveMatchFeedback(feedbackRepository),
        );
        await feedbackCubit.loadInitialData();

        final succeeded = await feedbackCubit.performDeckAction(
          feedbackCubit.state.currentDeckMatch!,
          MatchSwipeAction.request,
        );

        expect(succeeded, isTrue);
        expect(feedbackCubit.state.currentDeckIndex, 1);
        expect(
          feedbackCubit.state.actionErrorMessage,
          contains('analytics will not include it'),
        );
        expect(feedbackCubit.analytics.ratedCount, 0);

        await feedbackCubit.undoLastDeckAction();
        expect(feedbackRepository.clearCalls, 0);
        expect(feedbackCubit.state.currentDeckIndex, 0);
        await feedbackCubit.close();
      },
    );

    test('undo keeps a match that was liked before this deck action', () async {
      final likedMatches = InMemoryLikedMatchesDataSource();
      final repeatCubit = _buildCubit(likedMatchesDataSource: likedMatches);
      await repeatCubit.loadInitialData();
      repeatCubit.setViewMode(MatchingViewMode.deck);
      final firstMatch = repeatCubit.state.currentDeckMatch!;
      await likedMatches.addLikedMatch(firstMatch);

      await repeatCubit.performDeckAction(firstMatch, MatchSwipeAction.request);
      await repeatCubit.undoLastDeckAction();

      expect(
        (await likedMatches.getLikedMatches()).single.projectId,
        firstMatch.projectId,
      );
      await repeatCubit.close();
    });

    test(
      'prompt over 1000 chars produces validation error, not crash',
      () async {
        await cubit.loadInitialData();
        cubit.updatePrompt('x' * 1001);
        await cubit.generateMatches();
        expect(cubit.state.errorMessage, isNotNull);
        expect(cubit.state.isGenerating, isFalse);
      },
    );

    test('initial state starts in MatchingStatus.loading on deck', () {
      expect(cubit.state.status, MatchingStatus.loading);
      expect(cubit.state.isLoadingState, isTrue);
      expect(cubit.state.isSuccess, isFalse);
      expect(cubit.state.isFailure, isFalse);
      expect(
        const MatchingState(
          profile: _testProfile,
          status: MatchingStatus.initial,
        ).isInitial,
        isTrue,
      );
    });

    test('loading and success state transitions on loadInitialData', () async {
      final statuses = <MatchingStatus>[];
      final sub = cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.loadInitialData();
      await pumpEventQueue();
      expect(
        statuses,
        containsAllInOrder([MatchingStatus.loading, MatchingStatus.success]),
      );
      expect(cubit.state.status, MatchingStatus.success);
      expect(cubit.state.isSuccess, isTrue);
      await sub.cancel();
    });

    test('empty state when user profile has empty declaredSkills', () async {
      final emptySkillsCubit = _buildCubit(
        profile: const UserProfile(
          uid: 'no-skills',
          declaredSkills: [],
          githubLanguages: {},
          publicRepoCount: 0,
          totalContributions: 0,
        ),
      );
      await emptySkillsCubit.loadInitialData();
      expect(emptySkillsCubit.state.status, MatchingStatus.empty);
      expect(emptySkillsCubit.state.isEmptyState, isTrue);
      expect(emptySkillsCubit.state.failure, isA<NoMatchesFailure>());
      await emptySkillsCubit.close();
    });

    test('empty state when remote returns empty matches', () async {
      final emptyRemote = _CountingRemoteDataSource(
        const MatchResponseModel(promptVersion: 'v1', matches: []),
      );
      final emptyCubit = _buildCubit(remoteDataSource: emptyRemote);
      await emptyCubit.loadInitialData();
      expect(emptyCubit.state.status, MatchingStatus.empty);
      expect(emptyCubit.state.isEmptyState, isTrue);
      expect(emptyCubit.state.failure, isA<NoMatchesFailure>());
      await emptyCubit.close();
    });

    test('failure state when remote throws MatchingFailure', () async {
      final failingCubit = _buildCubit(
        remoteDataSource: _FailingRemoteDataSource(const NetworkFailure()),
      );
      await failingCubit.loadInitialData();
      expect(failingCubit.state.status, MatchingStatus.failure);
      expect(failingCubit.state.isFailure, isTrue);
      expect(failingCubit.state.failure, isA<NetworkFailure>());
      await failingCubit.close();
    });

    test(
      'retry repeats loadInitialData when last request was loadInitialData',
      () async {
        final countingRemote = _CountingRemoteDataSource(
          const MatchResponseModel(promptVersion: 'v1', matches: []),
        );
        final retryCubit = _buildCubit(remoteDataSource: countingRemote);
        await retryCubit.loadInitialData();
        expect(countingRemote.callCount, 1);
        expect(countingRemote.requests.last.prompt, isNull);
        await retryCubit.retry();
        expect(countingRemote.callCount, 2);
        expect(countingRemote.requests.last.prompt, isNull);
        await retryCubit.close();
      },
    );

    test(
      'retry repeats generateMatches when last request was generateMatches',
      () async {
        final countingRemote = _CountingRemoteDataSource(
          const MatchResponseModel(promptVersion: 'v1', matches: []),
        );
        final retryCubit = _buildCubit(remoteDataSource: countingRemote);
        retryCubit.updatePrompt('flutter widgets');
        await retryCubit.generateMatches();
        expect(countingRemote.callCount, 1);
        expect(countingRemote.requests.last.prompt, 'flutter widgets');
        await retryCubit.retry();
        expect(countingRemote.callCount, 2);
        expect(countingRemote.requests.last.prompt, 'flutter widgets');
        await retryCubit.close();
      },
    );

    test('analytics reflects deck swipe actions and skill overlap', () async {
      await cubit.loadInitialData();
      expect(cubit.analytics.isEmpty, isTrue);

      await cubit.performDeckAction(
        cubit.state.matches.first,
        MatchSwipeAction.request,
      );

      expect(cubit.analytics.isEmpty, isFalse);
      expect(cubit.analytics.ratedCount, 1);
      expect(cubit.analytics.positivePercentage, 100);
      expect(cubit.analytics.skillsMatchedCount, 2);
    });

    test(
      'analytics refresh reads new feedback without generating matches',
      () async {
        final remote = _CountingRemoteDataSource(
          const MatchResponseModel(promptVersion: 'v1', matches: []),
        );
        final feedbackRepository = _MutableFeedbackRepository();
        final analyticsCubit = _buildCubit(
          remoteDataSource: remote,
          getMatchingAnalyticsUseCase: GetMatchingAnalyticsUseCase(
            getUserFeedback: GetUserFeedbackUseCase(feedbackRepository),
            profileRepository: _TestMatchingProfileRepository(),
          ),
        );

        await analyticsCubit.loadAnalytics();
        expect(analyticsCubit.state.analytics.ratedCount, 0);

        feedbackRepository.records.add(
          FeedbackRecord(
            id: 'user-123_project-1',
            userId: _testProfile.uid,
            projectId: 'project-1',
            action: 'like',
            timestamp: DateTime(2026, 12, 4),
          ),
        );
        await analyticsCubit.loadAnalytics();

        expect(analyticsCubit.state.analytics.ratedCount, 1);
        expect(analyticsCubit.state.analytics.positivePercentage, 100);
        expect(feedbackRepository.calls, 2);
        expect(remote.callCount, 0);
        await analyticsCubit.close();
      },
    );
  });

  group('Matching UI Components & Screens', () {
    late MatchingCubit cubit;

    setUp(() {
      cubit = _buildCubit();
    });

    tearDown(() async {
      await cubit.close();
    });

    testWidgets(
      'MatchFeedScreen in deck mode shows DraggableMatchCard after load',
      (tester) async {
        await tester.runAsync(() async {
          await cubit.loadInitialData();
        });
        cubit.setViewMode(MatchingViewMode.deck);

        await tester.pumpWidget(
          MaterialApp(
            home: MatchFeedScreen(
              cubit: cubit,
              initialViewMode: MatchingViewMode.deck,
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(DraggableMatchCard), findsOneWidget);
        expect(find.text('flutter/packages'), findsOneWidget);
      },
    );

    testWidgets('failed feedback write warns but advances to the next match', (
      tester,
    ) async {
      final feedbackCubit = _buildCubit(
        saveMatchFeedback: SaveMatchFeedback(
          _FailingMatchingFeedbackRepository(),
        ),
      );
      await tester.runAsync(() async {
        await feedbackCubit.loadInitialData();
      });
      feedbackCubit.setViewMode(MatchingViewMode.deck);

      await tester.pumpWidget(
        MaterialApp(
          home: MatchFeedScreen(
            cubit: feedbackCubit,
            initialViewMode: MatchingViewMode.deck,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Save this match'));
      await tester.pumpAndSettle();

      expect(feedbackCubit.state.currentDeckIndex, 1);
      expect(find.textContaining('Your rating was not saved'), findsOneWidget);
      await feedbackCubit.close();
    });

    testWidgets('AiAnalyticsScreen renders stat cards and transparency card', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await cubit.loadInitialData();
        await cubit.performDeckAction(
          cubit.state.matches.first,
          MatchSwipeAction.request,
        );
      });

      await tester.pumpWidget(
        MaterialApp(home: AiAnalyticsScreen(cubit: cubit)),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI Analytics'), findsOneWidget);
      expect(find.text('Recommendation insights'), findsOneWidget);
      expect(find.text('Matches rated'), findsOneWidget);
      expect(find.text('Positive signals'), findsOneWidget);
      expect(find.text('Skills matched'), findsOneWidget);
    });

    testWidgets(
      'AiAnalyticsScreen shows the real empty state when user has zero ratings',
      (tester) async {
        await tester.runAsync(() async {
          await cubit.loadInitialData();
        });

        await tester.pumpWidget(
          MaterialApp(home: AiAnalyticsScreen(cubit: cubit)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Rate matches to see insights'), findsOneWidget);
        expect(find.text('Recommendation insights'), findsNothing);
        expect(find.text('18'), findsNothing);
        expect(find.text('Refresh'), findsOneWidget);
      },
    );

    testWidgets('analytics shows loading and user-safe Firestore errors', (
      tester,
    ) async {
      final completer = Completer<Result<List<FeedbackRecord>>>();
      final analyticsUseCase = GetMatchingAnalyticsUseCase(
        getUserFeedback: GetUserFeedbackUseCase(
          _ControlledFeedbackRepository(completer.future),
        ),
        profileRepository: _TestMatchingProfileRepository(),
      );
      final analyticsCubit = _buildCubit(
        getMatchingAnalyticsUseCase: analyticsUseCase,
      );

      await tester.pumpWidget(
        MaterialApp(home: AiAnalyticsScreen(cubit: analyticsCubit)),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      completer.complete(const FailureResult(PermissionFailure()));
      await tester.pumpAndSettle();

      expect(find.text('Could not load insights'), findsOneWidget);
      expect(find.text('You do not have permission'), findsOneWidget);

      await analyticsCubit.close();
    });

    testWidgets(
      'analytics tuning is local until refining and does not generate matches',
      (tester) async {
        final remote = _CountingRemoteDataSource(
          const MatchResponseModel(
            promptVersion: 'v1',
            matches: [
              MatchItemModel(
                projectId: 'analytics-project',
                projectName: 'Analytics project',
                description: 'Project for analytics test.',
                githubUrl: 'https://github.com/test/analytics',
                neededSkills: ['Flutter', 'Dart'],
                score: 90,
                reason: 'Matches declared skills.',
              ),
            ],
          ),
        );
        final matchingCubit = _buildCubit(remoteDataSource: remote);
        await matchingCubit.loadInitialData();
        await matchingCubit.performDeckAction(
          matchingCubit.state.matches.first,
          MatchSwipeAction.request,
        );

        Object? receivedArguments;
        await tester.pumpWidget(
          MaterialApp(
            home: AiAnalyticsScreen(cubit: matchingCubit),
            onGenerateRoute: (settings) {
              receivedArguments = settings.arguments;
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('AI Studio route')),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Beginner-friendly'));
        await tester.tap(find.text('Beginner-friendly'));
        await tester.pumpAndSettle();
        expect(
          matchingCubit.state.preferences.priority,
          MatchingPriority.skills,
        );
        expect(matchingCubit.state.preferences.prompt, isEmpty);
        expect(remote.callCount, 1);

        await tester.ensureVisible(find.text('Refine AI prompt'));
        await tester.tap(find.text('Refine AI prompt'));
        await tester.pumpAndSettle();

        expect(receivedArguments, same(matchingCubit));
        expect(
          matchingCubit.state.preferences.priority,
          MatchingPriority.beginnerFriendly,
        );
        expect(
          matchingCubit.state.preferences.prompt,
          contains('beginner-friendly'),
        );
        expect(remote.callCount, 1);

        await matchingCubit.close();
      },
    );
  });
}
