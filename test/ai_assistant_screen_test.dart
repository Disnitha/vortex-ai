import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vortex_ai/core/theme/app_theme.dart';
import 'package:vortex_ai/features/ai_assistant/ai_assistant_screen.dart';

void main() {
  Widget createScreen() {
    return MaterialApp(theme: AppTheme.dark, home: const AiAssistantScreen());
  }

  group('AiAssistantScreen', () {
    testWidgets('shows welcome message and suggested prompts', (tester) async {
      await tester.pumpWidget(createScreen());

      expect(find.text('Vortex AI'), findsOneWidget);
      expect(find.textContaining("I'm Vortex AI"), findsOneWidget);
      expect(find.text('LOCAL MODE'), findsOneWidget);
      expect(find.text('Help me plan my day'), findsOneWidget);
      expect(find.text('Help me organize my tasks'), findsOneWidget);
    });

    testWidgets('sends a greeting and displays a local reply', (tester) async {
      await tester.pumpWidget(createScreen());

      await tester.enterText(
        find.byKey(const Key('assistant_message_input')),
        'Hello',
      );
      await tester.tap(find.byKey(const Key('assistant_send_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Hello'), findsOneWidget);
      expect(
        find.textContaining('Ready to make today productive?'),
        findsNothing,
      );
      expect(find.textContaining('I am Vortex AI.'), findsOneWidget);
    });

    testWidgets('does not send an empty message', (tester) async {
      await tester.pumpWidget(createScreen());

      await tester.tap(find.byKey(const Key('assistant_send_button')));
      await tester.pump();

      expect(find.textContaining("I'm Vortex AI"), findsOneWidget);
      expect(find.textContaining('I am using Vortex AI'), findsNothing);
    });

    testWidgets('organize suggestion requests outstanding tasks', (
      tester,
    ) async {
      await tester.pumpWidget(createScreen());

      await tester.tap(find.text('Help me organize my tasks'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Help me organize my tasks'), findsOneWidget);
      expect(
        find.textContaining('outstanding tasks').evaluate().isNotEmpty ||
            find.textContaining('no pending tasks').evaluate().isNotEmpty,
        isTrue,
      );
    });
  });
}
