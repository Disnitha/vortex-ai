import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:vortex_ai/core/services/interval_settings_repository.dart';
import 'package:vortex_ai/features/scheduler/ai_scheduler/scheduling_coordinator.dart';
import 'package:vortex_ai/models/interval_settings.dart';
import 'package:vortex_ai/models/scheduled_task.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  late Directory tempDirectory;

  final repository = IntervalSettingsRepository.instance;
  final coordinator = SchedulingCoordinator();

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'vortex_coordinator_settings_test_',
    );
    Hive.init(tempDirectory.path);
  });

  setUp(() async {
    await repository.init();
    await repository.resetSettings();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  group('SchedulingCoordinator interval settings', () {
    test('uses custom work duration and short breaks', () async {
      await repository.saveSettings(
        const IntervalSettings(
          workDurationMinutes: 30,
          shortBreakMinutes: 5,
          longBreakMinutes: 15,
          sessionsBeforeLongBreak: 3,
          breaksEnabled: true,
        ),
      );

      final start = DateTime(2026, 10, 18, 8);
      final end = DateTime(2026, 10, 18, 10);

      final task = Task(
        id: 'custom-interval-task',
        title: 'Custom interval task',
        estimatedMinutes: 65,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      final workBlocks = result.where((block) => !block.isBreak).toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));

      final breakBlocks = result.where((block) => block.isBreak).toList();

      expect(workBlocks.map((block) => block.duration.inMinutes).toList(), [
        30,
        30,
        5,
      ]);

      expect(breakBlocks, hasLength(2));
      expect(breakBlocks.map((block) => block.duration.inMinutes).toList(), [
        5,
        5,
      ]);

      expect(
        breakBlocks.every(
          (block) => block.blockType == ScheduledBlockType.shortBreak,
        ),
        isTrue,
      );
    });

    test('does not add breaks when saved settings disable them', () async {
      await repository.saveSettings(
        const IntervalSettings(
          workDurationMinutes: 30,
          shortBreakMinutes: 5,
          longBreakMinutes: 15,
          sessionsBeforeLongBreak: 3,
          breaksEnabled: false,
        ),
      );

      final start = DateTime(2026, 10, 18, 8);
      final end = DateTime(2026, 10, 18, 10);

      final task = Task(
        id: 'no-break-task',
        title: 'Task without breaks',
        estimatedMinutes: 65,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      expect(result, hasLength(1));
      expect(result.every((block) => !block.isBreak), isTrue);
      expect(result.single.duration.inMinutes, 65);
    });
    test(
      'does not carry break sessions over from an unscheduled task',
      () async {
        await repository.saveSettings(
          const IntervalSettings(
            workDurationMinutes: 10,
            shortBreakMinutes: 5,
            longBreakMinutes: 30,
            sessionsBeforeLongBreak: 3,
            breaksEnabled: true,
          ),
        );

        final start = DateTime(2026, 10, 18, 8);
        final end = DateTime(2026, 10, 18, 8, 45);

        final failedTask = Task(
          id: 'failed-task',
          title: 'Task that cannot finish',
          estimatedMinutes: 40,
          createdAt: start,
        );

        final successfulTask = Task(
          id: 'successful-task',
          title: 'Task that should finish',
          estimatedMinutes: 20,
          createdAt: start,
        );

        final result = coordinator.generateSchedule(
          tasks: [failedTask, successfulTask],
          availableStart: start,
          availableEnd: end,
          enableBreaks: true,
          preserveTaskOrder: true,
        );

        final workBlocks = result.where((block) => !block.isBreak).toList();
        final breakBlocks = result.where((block) => block.isBreak).toList();

        expect(workBlocks, hasLength(2));
        expect(
          workBlocks.every((block) => block.taskId == successfulTask.id),
          isTrue,
        );

        expect(breakBlocks, hasLength(1));
        expect(breakBlocks.single.blockType, ScheduledBlockType.shortBreak);
        expect(breakBlocks.single.duration.inMinutes, 5);
      },
    );
  });
}
