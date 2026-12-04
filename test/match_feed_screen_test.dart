import 'package:devsync_open_source_collaboration_app/features/matching/data/datasources/liked_matches_local_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/datasources/matching_local_data_source.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/data/repositories/matching_repository_impl.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/match_item.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/user_profile.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/usecases/get_ranked_matches_usecase.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/domain/usecases/save_match_feedback.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/presentation/cubit/matching_cubit.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/presentation/screens/match_feed_screen.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/presentation/widgets/draggable_match_card.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/presentation/widgets/match_card_deck.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'features/matching/mocks/mock_matching_remote_data_source.dart';
import 'helpers/fake_matching_feedback_repository.dart';

const _testProfile = UserProfile(
  uid: 'test-uid-001',
  declaredSkills: ['Flutter', 'Dart'],
  githubLanguages: {'Dart': 80, 'Python': 20},
  publicRepoCount: 14,
  totalContributions: 200,
);

void main() {
  late MatchingCubit cubit;

  setUp(() async {
    final repository = MatchingRepositoryImpl(
      remoteDataSource: MockMatchingRemoteDataSource(),
      localDataSource: InMemoryMatchingLocalDataSource(),
    );
    cubit = MatchingCubit(
      repository: repository,
      likedMatchesDataSource: InMemoryLikedMatchesDataSource(),
      getRankedMatchesUseCase: GetRankedMatchesUseCase(repository),
      saveMatchFeedback: SaveMatchFeedback(FakeMatchingFeedbackRepository()),
      profile: _testProfile,
    );
    await cubit.loadInitialData();
    cubit.setViewMode(MatchingViewMode.deck);
  });

  tearDown(() async {
    await cubit.close();
  });

  testWidgets('a left swipe completes a match as a skip', (tester) async {
    MatchSwipeAction? action;
    const match = MatchItem(
      projectId: 'project-1',
      projectName: 'flutter/packages',
      description: 'Packages for Flutter developers.',
      githubUrl: 'https://github.com/flutter/packages',
      neededSkills: ['Flutter', 'Dart', 'CI/CD'],
      score: 92,
      reason: 'Strong Flutter fit.',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: DraggableMatchCard(
              match: match,
              onAction: (value) => action = value,
            ),
          ),
        ),
      ),
    );

    await tester.fling(
      find.byType(DraggableMatchCard),
      const Offset(-280, 0),
      1200,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(action, MatchSwipeAction.skip);
  });

  testWidgets('swiping the feed card advances to the next ranked project', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MaterialApp(home: MatchFeedScreen(cubit: cubit)));
    await tester.pumpAndSettle();

    expect(find.text('flutter/packages'), findsOneWidget);

    await tester.fling(
      find.byType(DraggableMatchCard),
      const Offset(-280, 0),
      1200,
    );
    await tester.pumpAndSettle();

    expect(cubit.state.currentDeckIndex, 1);
    expect(find.text('appwrite/appwrite'), findsOneWidget);
    expect(find.textContaining('flutter/packages skipped'), findsOneWidget);

    await tester.fling(
      find.byType(DraggableMatchCard),
      const Offset(280, 0),
      1200,
    );
    await tester.pumpAndSettle();

    expect(cubit.state.currentDeckIndex, 2);
    expect(find.text('pocketbase/pocketbase'), findsOneWidget);
  });

  testWidgets('the feed stacks upcoming matches behind the draggable card', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: MatchFeedScreen(cubit: cubit)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(MatchCardDeck), findsOneWidget);
    expect(find.text('flutter/packages'), findsOneWidget);
    expect(find.text('appwrite/appwrite'), findsOneWidget);
    expect(find.text('pocketbase/pocketbase'), findsOneWidget);
  });
}
