
import '../../../models/task.dart';
import 'time_block.dart';

class TimeBlockingEngine {
  TimeBlock? findAvailableSlot({
    required Task task,
    required DateTime availableStart,
    required DateTime availableEnd,
    required List<TimeBlock> existingBlocks,
  }) {
    if (task.estimatedMinutes <= 0) {
      return null;
    }

    final duration = Duration(minutes: task.estimatedMinutes);
    var candidateStart = availableStart;

    while (true) {
      final candidateEnd = candidateStart.add(duration);

      if (candidateEnd.isAfter(availableEnd)) {
        return null;
      }

      final overlappingBlock = existingBlocks
          .where((block) {
            return candidateStart.isBefore(block.endTime) &&
                candidateEnd.isAfter(block.startTime);
          })
          .fold<TimeBlock?>(
            null,
            (earliest, block) {
              if (earliest == null ||
                  block.endTime.isBefore(earliest.endTime)) {
                return block;
              }
              return earliest;
            },
          );

      if (overlappingBlock == null) {
        return TimeBlock(
          id: '${task.id}_${candidateStart.millisecondsSinceEpoch}',
          taskId: task.id,
          startTime: candidateStart,
          endTime: candidateEnd,
        );
      }

      candidateStart = overlappingBlock.endTime;
    }
  }
}
