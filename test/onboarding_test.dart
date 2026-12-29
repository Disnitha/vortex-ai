import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:vortex_ai/core/services/onboarding_repository.dart';
import 'package:vortex_ai/features/onboarding/onboarding_screen.dart';

class _FakeOnboardingStore implements OnboardingStore {
  bool completed = false;

  @override
  bool get isCompleted => completed;

  @override
  Future<void> markCompleted() async {
    completed = true;
  }
}

void main() {
  late Directory hiveDirectory;
  late Box<dynamic> box;
  late OnboardingRepository repository;

  setUp(() async {
    hiveDirectory = await Directory.systemTemp.createTemp(
      'vortex_onboarding_test_',
    );

    Hive.init(hiveDirectory.path);

    box = await Hive.openBox<dynamic>('test_preferences');
    repository = OnboardingRepository.forTesting(box);
  });

  tearDown(() async {
    await box.close();
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  test('onboarding is incomplete by default', () {
    expect(repository.isCompleted, isFalse);
  });

  test('completion is persisted in Hive', () async {
    await repository.markCompleted();

    expect(repository.isCompleted, isTrue);
    expect(box.get('onboarding_completed'), isTrue);
  });

  testWidgets('displays the first onboarding page', (tester) async {
    final store = _FakeOnboardingStore();

    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(repository: store, onComplete: () {}),
      ),
    );

    expect(find.text('Make every day count'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
  });

  testWidgets('navigates through all onboarding pages', (tester) async {
    final store = _FakeOnboardingStore();
    var completed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(
          repository: store,
          onComplete: () => completed = true,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();

    expect(find.text('Turn tasks into a plan'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();

    expect(find.text('Stay focused and in control'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-get-started')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(completed, isTrue);
    expect(store.isCompleted, isTrue);

    expect(completed, isTrue);
    expect(store.isCompleted, isTrue);
  });

  testWidgets('skip completes onboarding immediately', (tester) async {
    final store = _FakeOnboardingStore();
    var completed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(
          repository: store,
          onComplete: () => completed = true,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(completed, isTrue);
    expect(store.isCompleted, isTrue);
  });
}
