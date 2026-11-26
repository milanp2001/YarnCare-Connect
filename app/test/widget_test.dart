import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yarncare_connect/main.dart';
import 'package:yarncare_connect/question_builder.dart';

void main() {
  testWidgets('Question builder adds a question and labels it as not yet confirmed',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: QuestionBuilderPage()));
    expect(find.textContaining('No questions yet'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'What happens next?');
    await tester.tap(find.text('Add question'));
    await tester.pump();

    expect(find.text('What happens next?'), findsOneWidget);
    expect(find.text('Entered by you, not yet confirmed'), findsOneWidget);
  });

  testWidgets('Question builder shows a safety message for emergency words and adds nothing',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: QuestionBuilderPage()));

    await tester.enterText(find.byType(TextField), 'I have chest pain');
    await tester.tap(find.text('Add question'));
    await tester.pumpAndSettle();

    expect(find.text('This may be urgent'), findsOneWidget);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('App opens on the sign-in screen with the safety notice',
      (WidgetTester tester) async {
    await tester.pumpWidget(const YarnCareApp());

    expect(find.text('Sign in'), findsWidgets);
    expect(find.textContaining('does not translate, diagnose'), findsOneWidget);
    expect(find.text('Create an account'), findsOneWidget);
  });
}
