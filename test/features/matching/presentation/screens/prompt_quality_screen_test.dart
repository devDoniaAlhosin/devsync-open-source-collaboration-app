import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:devsync_open_source_collaboration_app/features/matching/domain/entities/prompt_quality_metrics.dart';
import 'package:devsync_open_source_collaboration_app/features/matching/presentation/screens/prompt_quality_screen.dart';

void main() {
  group('PromptQualityScreen', () {
    testWidgets(
      'shows unavailable error when metrics are null and no cubit is provided',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: PromptQualityScreen(metrics: null)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Prompt quality'), findsOneWidget);
        expect(find.text('Could not load prompt quality'), findsOneWidget);
        expect(
          find.text('Prompt quality analytics are unavailable.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('shows "No data yet" when metrics versions are empty', (
      tester,
    ) async {
      final emptyMetrics = PromptQualityMetrics(versions: const []);

      await tester.pumpWidget(
        MaterialApp(home: PromptQualityScreen(metrics: emptyMetrics)),
      );
      await tester.pump();

      expect(find.text('No data yet'), findsOneWidget);
      expect(
        find.textContaining('Generation telemetry and versioned feedback'),
        findsOneWidget,
      );
    });

    testWidgets('renders real metrics when provided', (tester) async {
      final realMetrics = PromptQualityMetrics(
        versions: const [
          PromptQualityVersion(
            label: 'v1.0',
            relevance: 75,
            likes: 3,
            skips: 1,
          ),
          PromptQualityVersion(
            label: 'v2.0',
            relevance: 88,
            likes: 7,
            skips: 1,
          ),
        ],
        averageMatchTime: const Duration(seconds: 3),
        timelyAlertsPercentage: 95,
      );

      await tester.pumpWidget(
        MaterialApp(home: PromptQualityScreen(metrics: realMetrics)),
      );
      await tester.pump();

      expect(find.text('v2.0 rated relevance'), findsOneWidget);
      expect(find.text('88%'), findsOneWidget);
      expect(find.text('Average match generation time'), findsOneWidget);
      expect(find.text('3.0s'), findsOneWidget);
      expect(find.text('Rated relevance by prompt version'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Alert delivery timing is unavailable'),
        200,
      );
      expect(
        find.textContaining('Alert delivery timing is unavailable'),
        findsOneWidget,
      );
    });

    testWidgets('hides timing cards when timing metrics are absent', (
      tester,
    ) async {
      final metrics = PromptQualityMetrics(
        versions: const [PromptQualityVersion(label: 'v1', relevance: 60)],
      );

      await tester.pumpWidget(
        MaterialApp(home: PromptQualityScreen(metrics: metrics)),
      );
      await tester.pump();

      expect(find.text('Rated relevance by prompt version'), findsOneWidget);
      expect(find.text('Average match generation time'), findsNothing);
      expect(find.text('Timely alerts'), findsNothing);
    });
  });
}
