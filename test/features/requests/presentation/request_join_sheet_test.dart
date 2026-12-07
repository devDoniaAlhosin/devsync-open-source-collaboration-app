import 'package:devsync_open_source_collaboration_app/core/result/result.dart';
import 'package:devsync_open_source_collaboration_app/features/requests/domain/entities/collaboration_request.dart';
import 'package:devsync_open_source_collaboration_app/features/requests/presentation/widgets/request_join_sheet.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('suggestion highlights skills shared with the project', (
    tester,
  ) async {
    final request = _request();
    await tester.pumpWidget(
      _sheetApp(
        request: request,
        contributorSkills: const ['Flutter', 'Dart'],
        projectSkills: const ['DevOps', 'flutter'],
      ),
    );

    await tester.tap(find.text('Open join sheet'));
    await tester.pumpAndSettle();

    final message = tester
        .widget<TextField>(find.byType(TextField))
        .controller!;
    expect(message.text, contains('flutter'));
    expect(message.text, contains('matches my skills'));
    expect(message.text, isNot(contains('DevOps')));
    expect(message.text.length, lessThanOrEqualTo(280));
  });

  testWidgets('suggestion shares user skills without claiming a match', (
    tester,
  ) async {
    final request = _request();
    await tester.pumpWidget(
      _sheetApp(
        request: request,
        contributorSkills: const ['React', 'TypeScript'],
        projectSkills: const ['Kubernetes'],
      ),
    );

    await tester.tap(find.text('Open join sheet'));
    await tester.pumpAndSettle();

    final message = tester
        .widget<TextField>(find.byType(TextField))
        .controller!;
    expect(message.text, contains('React, TypeScript'));
    expect(message.text, isNot(contains('matches my skills')));
  });
}

Widget _sheetApp({
  required RequestItem request,
  required List<String> contributorSkills,
  required List<String> projectSkills,
}) {
  return MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () {
              showRequestJoinSheet(
                context,
                item: request,
                maintainerName: 'Sam',
                contributorSkills: contributorSkills,
                projectSkills: projectSkills,
                onSend: (_) async => Success(request),
              );
            },
            child: const Text('Open join sheet'),
          ),
        ),
      ),
    ),
  );
}

RequestItem _request() => const RequestItem(
  initials: 'DS',
  title: 'DevSync',
  subtitle: 'Pending',
  status: RequestStatus.pending,
  type: RequestType.sent,
);
