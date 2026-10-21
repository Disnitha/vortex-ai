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
      expect(find.text('DEMO MODE'), findsOneWidget);
      expect(find.text('Help me plan my day'), findsOneWidget);
      expect(find.text('Help me organize my tasks'), findsOneWidget);
    });

    testWidgets('sends a message and displays a demo reply', (tester) async {
      await tester.pumpWidget(createScreen());

      await tester.enterText(
        find.byKey(const Key('assistant_message_input')),
        'Help me plan my day',
      );
      await tester.tap(find.byKey(const Key('assistant_send_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Help me plan my day'), findsOneWidget);
      expect(find.textContaining("Let's plan your day!"), findsOneWidget);
    });

    testWidgets('does not send an empty message', (tester) async {
      await tester.pumpWidget(createScreen());

      await tester.tap(find.byKey(const Key('assistant_send_button')));
      await tester.pump();

      expect(find.textContaining("I'm Vortex AI"), findsOneWidget);
      expect(find.textContaining("I'm currently running"), findsNothing);
    });

    testWidgets('suggestion tile sends its prompt', (tester) async {
      await tester.pumpWidget(createScreen());

      await tester.tap(find.text('Help me organize my tasks'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Help me organize my tasks'), findsOneWidget);
      expect(find.textContaining("Let's get organized!"), findsOneWidget);
    });
  });
}
