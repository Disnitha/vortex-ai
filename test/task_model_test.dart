import 'package:flutter_test/flutter_test.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  group('Task.copyWith', () {
    final task = Task(
      id: 'task_1',
      title: 'Physics Revision',
      description: 'Revise mechanics',
      deadline: DateTime(2026, 12, 1, 10),
      createdAt: DateTime(2026, 11, 16),
    );

    test('clears an existing description', () {
      final updated = task.copyWith(clearDescription: true);
      expect(updated.description, isNull);
    });

    test('preserves description when not changed', () {
      final updated = task.copyWith(title: 'Physics Practice');
      expect(updated.description, 'Revise mechanics');
    });

    test('updates description', () {
      final updated = task.copyWith(description: 'Revise electricity');
      expect(updated.description, 'Revise electricity');
    });

    test('clears deadline without affecting other fields', () {
      final updated = task.copyWith(clearDeadline: true);

      expect(updated.deadline, isNull);
      expect(updated.description, 'Revise mechanics');
      expect(updated.title, 'Physics Revision');
    });

    test('sets completedAt', () {
      final completedAt = DateTime(2026, 12, 29, 15);
      final updated = task.copyWith(completedAt: completedAt);

      expect(updated.completedAt, completedAt);
    });

    test('preserves completedAt when not changed', () {
      final completedAt = DateTime(2026, 12, 29, 15);
      final completedTask = task.copyWith(completedAt: completedAt);

      final updated = completedTask.copyWith(title: 'Updated title');

      expect(updated.completedAt, completedAt);
    });

    test('clears completedAt when requested', () {
      final completedTask = task.copyWith(
        completedAt: DateTime(2026, 12, 29, 15),
      );

      final updated = completedTask.copyWith(clearCompletedAt: true);

      expect(updated.completedAt, isNull);
    });
  });

  group('Task serialization', () {
    test('round-trips completedAt through map serialization', () {
      final completedAt = DateTime(2026, 12, 29, 15, 30);
      final task = Task(
        id: 'task_2',
        title: 'Completed task',
        status: TaskStatus.completed,
        completedAt: completedAt,
        createdAt: DateTime(2026, 12, 20),
      );

      final restored = Task.fromMap(task.toMap());

      expect(restored.completedAt, completedAt);
      expect(restored.status, TaskStatus.completed);
      expect(restored.id, task.id);
    });

    test('loads older task maps without completedAt', () {
      final task = Task(
        id: 'task_3',
        title: 'Older task',
        createdAt: DateTime(2026, 12, 20),
      );

      final map = task.toMap()..remove('completedAt');
      final restored = Task.fromMap(map);

      expect(restored.completedAt, isNull);
    });
  });
}
