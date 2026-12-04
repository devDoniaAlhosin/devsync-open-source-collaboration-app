import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:devsync_open_source_collaboration_app/features/matching/presentation/widgets/ai_analytics_trend_chart.dart';

void main() {
  group('AiAnalyticsTrendChart', () {
    testWidgets('renders dated feedback values and explains a single day', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AiAnalyticsTrendChart(
              trendValues: const [75],
              trendDates: [DateTime(2026, 12, 4)],
            ),
          ),
        ),
      );

      expect(find.text('Feedback trend'), findsOneWidget);
      expect(find.text('12/4'), findsOneWidget);
      expect(
        find.text('Rate matches on another day to compare your trend.'),
        findsOneWidget,
      );
    });

    testWidgets('handles feedback with no usable timestamps', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AiAnalyticsTrendChart(trendValues: [], trendDates: []),
          ),
        ),
      );

      expect(
        find.text(
          'Your ratings do not include dates yet. New ratings will appear here.',
        ),
        findsOneWidget,
      );
    });
  });
}
