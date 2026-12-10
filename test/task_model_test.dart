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
  });
}
