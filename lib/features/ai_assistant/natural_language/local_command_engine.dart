import '../../../core/services/task_repository.dart';
import '../../../models/task.dart';

class LocalCommandEngine {
  LocalCommandEngine({TaskRepository? taskRepository})
    : _taskRepository = taskRepository ?? TaskRepository.instance;

  final TaskRepository _taskRepository;
  List<String>? _pendingCompletionChoiceIds;
  List<String>? _pendingStartChoiceIds;

  Future<String> respondTo(String input) async {
    final text = input.trim();

    if (text.isEmpty) {
      return 'Type a message and I will try to help.';
    }

    final normalized = text.toLowerCase();

    // Resolve a task selection from a previous completion clarification.
    // Resolve task selections from previous clarifications.
    final pendingIds = _pendingCompletionChoiceIds;
    final pendingStartIds = _pendingStartChoiceIds;

    if ((pendingIds != null || pendingStartIds != null) &&
        RegExp(
          r'^(?:please\s+)?(?:cancel|never mind|nevermind|forget it|stop)[.! ]*$',
          caseSensitive: false,
        ).hasMatch(text.trim())) {
      _pendingCompletionChoiceIds = null;
      _pendingStartChoiceIds = null;
      return 'No problem! I have cancelled that selection. No tasks were changed.';
    }

    if (pendingIds != null &&
        RegExp(
          r'^(?:please\s+)?(?:cancel|never mind|nevermind|forget it|stop)[.! ]*$',
          caseSensitive: false,
        ).hasMatch(text.trim())) {
      _pendingCompletionChoiceIds = null;
      return 'No problem! I have cancelled that selection. No tasks were changed.';
    }

    if (pendingIds != null) {
      final selection = normalized
          .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      // Support selecting a task by its position in the list.
      final ordinalMatch = RegExp(
        r'^(?:the\s+)?(first|second|third|fourth|fifth|1st|2nd|3rd|4th|5th|number\s+[1-5]|[1-5])(?:\s+one)?$',
      ).firstMatch(selection);

      if (ordinalMatch != null) {
        final ordinal = ordinalMatch.group(1)!;
        final number = switch (ordinal) {
          'first' || '1st' || 'number 1' || '1' => 1,
          'second' || '2nd' || 'number 2' || '2' => 2,
          'third' || '3rd' || 'number 3' || '3' => 3,
          'fourth' || '4th' || 'number 4' || '4' => 4,
          'fifth' || '5th' || 'number 5' || '5' => 5,
          _ => 0,
        };

        if (number >= 1 && number <= pendingIds.length) {
          final selectedId = pendingIds[number - 1];

          final selectedTasks = _taskRepository.tasks
              .where((task) => task.id == selectedId)
              .toList();

          if (selectedTasks.length == 1) {
            _pendingCompletionChoiceIds = null;
            return _completeTask(selectedTasks.first.title);
          }
        }
      }

      final cleanedSelection = selection.replaceFirst(
        RegExp(r'^(the|my)\s+'),
        '',
      );

      final matchingTasks = _taskRepository.tasks.where((task) {
        if (!pendingIds.contains(task.id)) return false;

        final title = task.title.toLowerCase().trim();

        return title == selection ||
            title == cleanedSelection ||
            title.contains(cleanedSelection);
      }).toList();

      if (matchingTasks.length == 1 && cleanedSelection.isNotEmpty) {
        _pendingCompletionChoiceIds = null;
        return _completeTask(matchingTasks.first.title);
      }
    }

    if (pendingStartIds != null) {
      final selection = normalized
          .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      final ordinalMatch = RegExp(
        r'^(?:the\s+)?(first|second|third|fourth|fifth|1st|2nd|3rd|4th|5th|number\s+[1-5]|[1-5])(?:\s+one)?$',
      ).firstMatch(selection);

      if (ordinalMatch != null) {
        final ordinal = ordinalMatch.group(1)!;
        final number = switch (ordinal) {
          'first' || '1st' || 'number 1' || '1' => 1,
          'second' || '2nd' || 'number 2' || '2' => 2,
          'third' || '3rd' || 'number 3' || '3' => 3,
          'fourth' || '4th' || 'number 4' || '4' => 4,
          'fifth' || '5th' || 'number 5' || '5' => 5,
          _ => 0,
        };

        if (number >= 1 && number <= pendingStartIds.length) {
          final selectedId = pendingStartIds[number - 1];

          final selectedTasks = _taskRepository.tasks
              .where((task) => task.id == selectedId)
              .toList();

          if (selectedTasks.length == 1) {
            _pendingStartChoiceIds = null;
            return _startTask(selectedTasks.first.title);
          }
        }
      }

      final cleanedSelection = selection.replaceFirst(
        RegExp(r'^(the|my)\s+'),
        '',
      );

      final matchingTasks = _taskRepository.tasks.where((task) {
        if (!pendingStartIds.contains(task.id)) return false;

        final title = task.title.toLowerCase().trim();

        return title == selection ||
            title == cleanedSelection ||
            title.contains(cleanedSelection);
      }).toList();

      if (matchingTasks.length == 1 && cleanedSelection.isNotEmpty) {
        _pendingStartChoiceIds = null;
        return _startTask(matchingTasks.first.title);
      }
    }

    if (_isGreeting(normalized)) {
      return 'Hey! I am Vortex AI. I can manage your saved tasks locally. '
          'Try asking me to show your pending tasks or create a new task.';
    }

    if (_asksForCompletedTasks(normalized)) {
      return _listCompletedTasks();
    }

    if (_asksForQuickTask(normalized)) {
      return _recommendQuickTask();
    }

    if (_asksWhatToDoNext(normalized)) {
      return _recommendNextTask();
    }

    if (_asksAboutUpcomingDeadlines(normalized)) {
      return _listUpcomingDeadlines();
    }

    if (_asksForMostUrgentTask(normalized)) {
      return _recommendMostUrgentTask();
    }

    if (_asksForPendingTasks(normalized)) {
      return _listPendingTasks();
    }

    final availableMinutes = _extractAvailableMinutes(normalized);

    if (availableMinutes != null &&
        _asksForAvailableTimeRecommendation(normalized)) {
      return _recommendTaskForAvailableTime(
        availableMinutes,
        beforeClass: normalized.contains('before class'),
      );
    }

    final startMatch = RegExp(
      r'^(?:please\s+)?(?:start|begin)\s+(.+?)[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (startMatch != null) {
      _clearPendingTaskSelections();
      return _startTask(startMatch.group(1)!.trim());
    }

    final reopenMatch = RegExp(
      r'^(?:please\s+)?(?:reopen|re-open)\s+(.+?)[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (reopenMatch != null) {
      _clearPendingTaskSelections();
      return _reopenTask(reopenMatch.group(1)!.trim());
    }

    final statusMatch =
        RegExp(
          r"^(?:(?:what is|what's)\s+the\s+status\s+of|status\s+of)\s+(.+?)[?.!]*$",
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'^(?:is)\s+(.+?)\s+(?:completed|done|finished|pending|in progress|missed)[?.!]*$',
          caseSensitive: false,
        ).firstMatch(text);

    if (statusMatch != null) {
      return _getTaskStatus(statusMatch.group(1)!.trim());
    }

    final createMatch =
        RegExp(
          r'^(?:please\s+)?(?:create|add|make)\s+(?:a\s+)?task\s+(?:called|named)\s+(.+)$',
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'^(?:i need to|i have to|i want to|i should|i must)\s+(.+)$',
          caseSensitive: false,
        ).firstMatch(text);

    if (createMatch != null) {
      var title = createMatch.group(1)!.trim();
      var estimatedMinutes = 30;
      var priority = TaskPriority.medium;
      DateTime? deadline;

      // Extract an optional priority from the end of the task title.
      final priorityMatch = RegExp(
        r'\s+(?:(low|medium|high|urgent)(?:[- ]priority)?|priority\s*:\s*(low|medium|high|urgent))$',
        caseSensitive: false,
      ).firstMatch(title);

      if (priorityMatch != null) {
        final priorityName = (priorityMatch.group(1) ?? priorityMatch.group(2)!)
            .toLowerCase();

        priority = TaskPriority.values.firstWhere(
          (value) => value.name == priorityName,
        );

        title = title.substring(0, priorityMatch.start).trim();
      }

      // Extract a specific calendar date, weekday, or "tomorrow",
      // optionally with a time such as "at 5 PM".
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      int? deadlineHour;
      int? deadlineMinute;

      // Supports "at 5 PM", "at 8 AM", and 24-hour times such as "at 14:30".
      final timeMatch = RegExp(
        r'\s+at\s+(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?\b',
        caseSensitive: false,
      ).firstMatch(title);

      if (timeMatch != null) {
        var hour = int.parse(timeMatch.group(1)!);
        final minute = int.parse(timeMatch.group(2) ?? '0');
        final period = timeMatch.group(3)?.toUpperCase();

        if (minute > 59 ||
            (period != null && (hour < 1 || hour > 12)) ||
            (period == null && (hour > 23))) {
          return 'That time is invalid. Please provide a valid time.';
        }

        if (period == 'AM') {
          hour = hour == 12 ? 0 : hour;
        } else if (period == 'PM') {
          hour = hour == 12 ? 12 : hour + 12;
        }

        deadlineHour = hour;
        deadlineMinute = minute;

        title = title.replaceRange(timeMatch.start, timeMatch.end, '').trim();
      }

      // Supports "morning", "afternoon", "evening", and "night".
      final periodMatch = RegExp(
        r'\s+(morning|afternoon|evening|night)\b',
        caseSensitive: false,
      ).firstMatch(title);

      if (periodMatch != null && deadlineHour == null) {
        switch (periodMatch.group(1)!.toLowerCase()) {
          case 'morning':
            deadlineHour = 9;
            break;
          case 'afternoon':
            deadlineHour = 14;
            break;
          case 'evening':
            deadlineHour = 18;
            break;
          case 'night':
            deadlineHour = 20;
            break;
        }

        deadlineMinute = 0;
        title = title
            .replaceRange(periodMatch.start, periodMatch.end, '')
            .trim();
      }

      final dateMatch = RegExp(
        r'\s+on\s+(January|February|March|April|May|June|July|August|September|October|November|December)\s+(\d{1,2})$',
        caseSensitive: false,
      ).firstMatch(title);

      if (dateMatch != null) {
        const monthNames = [
          'January',
          'February',
          'March',
          'April',
          'May',
          'June',
          'July',
          'August',
          'September',
          'October',
          'November',
          'December',
        ];

        final month =
            monthNames.indexOf(
              dateMatch.group(1)![0].toUpperCase() +
                  dateMatch.group(1)!.substring(1).toLowerCase(),
            ) +
            1;
        final day = int.parse(dateMatch.group(2)!);

        var year = today.year;
        var parsedDate = DateTime(year, month, day);

        if (parsedDate.month != month || parsedDate.day != day) {
          return 'That calendar date is invalid. Please check the month and day.';
        }

        if (parsedDate.isBefore(today)) {
          year++;
          parsedDate = DateTime(year, month, day);
        }

        deadline = parsedDate;
        title = title.substring(0, dateMatch.start).trim();
      } else {
        final weekdayMatch = RegExp(
          r'\s+by\s+(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)$',
          caseSensitive: false,
        ).firstMatch(title);

        if (weekdayMatch != null) {
          const weekdays = {
            'monday': DateTime.monday,
            'tuesday': DateTime.tuesday,
            'wednesday': DateTime.wednesday,
            'thursday': DateTime.thursday,
            'friday': DateTime.friday,
            'saturday': DateTime.saturday,
            'sunday': DateTime.sunday,
          };

          final targetWeekday = weekdays[weekdayMatch.group(1)!.toLowerCase()]!;

          var daysUntil = (targetWeekday - today.weekday + 7) % 7;
          if (daysUntil == 0) {
            daysUntil = 7;
          }

          deadline = today.add(Duration(days: daysUntil));
          title = title.substring(0, weekdayMatch.start).trim();
        } else {
          final tomorrowMatch = RegExp(
            r'\s+tomorrow\b',
            caseSensitive: false,
          ).firstMatch(title);

          if (tomorrowMatch != null) {
            deadline = DateTime(now.year, now.month, now.day + 1);
            title = title
                .replaceRange(tomorrowMatch.start, tomorrowMatch.end, '')
                .trim();
          }
        }
      }

      if (deadline != null &&
          (deadlineHour != null || deadlineMinute != null)) {
        deadline = DateTime(
          deadline.year,
          deadline.month,
          deadline.day,
          deadlineHour ?? 0,
          deadlineMinute ?? 0,
        );
      }

      // Then extract the duration from the remaining title.
      final durationMatch = RegExp(
        r'\s+for\s+(\d+)\s+(minutes?|mins?|hours?|hrs?)$',
        caseSensitive: false,
      ).firstMatch(title);

      if (durationMatch != null) {
        final amount = int.parse(durationMatch.group(1)!);
        final unit = durationMatch.group(2)!.toLowerCase();

        estimatedMinutes = unit.startsWith('h') ? amount * 60 : amount;
        title = title.substring(0, durationMatch.start).trim();
      }

      if (title.isNotEmpty) {
        final normalizedTitle = title[0].toUpperCase() + title.substring(1);

        return _createTask(
          normalizedTitle,
          estimatedMinutes: estimatedMinutes,
          deadline: deadline,
          priority: priority,
        );
      }
    }

    final completeMatch =
        RegExp(
          r'^(?:please\s+)?(?:mark|set)\s+(.+?)\s+as\s+completed[.!]?$',
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'^(?:please\s+)?(?:complete|finish)\s+(.+?)[.!]?$',
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r"^(?:i(?:'ve| have)?\s+)?(?:finished|completed)\s+(?:my\s+)?(.+?)[.!]?$",
          caseSensitive: false,
        ).firstMatch(text);

    if (completeMatch != null) {
      _clearPendingTaskSelections();
      return _completeTask(completeMatch.group(1)!.trim());
    }

    final isDurationCommand = RegExp(
      r'\b(?:estimated duration|duration|time estimate)\s+to\s+'
      r'\d+\s*(?:minutes?|mins?|hours?|hrs?)[.!]?$',
      caseSensitive: false,
    ).hasMatch(text);

    final renameMatch = isDurationCommand
        ? null
        : RegExp(
            r'^(?:please\s+)?(?:rename|change)\s+(.+?)\s+to\s+(.+?)[.!]?$',
            caseSensitive: false,
          ).firstMatch(text);

    if (renameMatch != null) {
      return _renameTask(
        renameMatch.group(1)!.trim(),
        renameMatch.group(2)!.trim(),
      );
    }

    final priorityListMatch = RegExp(
      r'^(?:which|what)\s+(?:of\s+)?(?:my\s+)?tasks\s+'
      r'(?:are|have)\s+(low|medium|high|urgent)'
      r'(?:\s+priority)?[?!.]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (priorityListMatch != null) {
      return _listTasksByPriority(priorityListMatch.group(1)!.toLowerCase());
    }

    final unfinishedPriorityMatch = RegExp(
      r'^(?:show|list)\s+(?:me\s+)?(?:my\s+)?'
      r'(low|medium|high|urgent)(?:[- ]priority)?\s+'
      r'tasks\s+that\s+are\s+not\s+completed[?!.]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (unfinishedPriorityMatch != null) {
      return _listTasksByPriorityAndStatus(
        unfinishedPriorityMatch.group(1)!.toLowerCase(),
        excludeCompleted: true,
      );
    }

    final priorityMatch =
        RegExp(
          r'^(?:please\s+)?(?:set|change)\s+(?:my\s+)?(.+?)\s+'
          r'(?:to|as)\s+(low|medium|high|urgent)'
          r'(?:\s+priority)?[.!]?$',
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'^(?:please\s+)?make\s+(?:my\s+)?(.+?)\s+'
          r'(low|medium|high|urgent)(?:\s+priority)?[.!]?$',
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'^(?:please\s+)?give\s+(?:my\s+)?(.+?)\s+'
          r'(low|medium|high|urgent)\s+priority[.!]?$',
          caseSensitive: false,
        ).firstMatch(text);

    if (priorityMatch != null) {
      return _changeTaskPriority(
        priorityMatch.group(1)!.trim(),
        priorityMatch.group(2)!.toLowerCase(),
      );
    }

    final removeDeadlineMatch = RegExp(
      r'^(?:please\s+)?(?:remove|clear)\s+(.+?)\s+deadline[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (removeDeadlineMatch != null) {
      return _removeTaskDeadline(removeDeadlineMatch.group(1)!.trim());
    }

    final deadlineMatch = RegExp(
      r'^(?:please\s+)?(?:set|change)\s+(.+?)\s+deadline\s+to\s+(.+?)[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (deadlineMatch != null) {
      return _setTaskDeadline(
        deadlineMatch.group(1)!.trim(),
        deadlineMatch.group(2)!.trim(),
      );
    }

    final durationMatch = RegExp(
      r'^(?:please\s+)?(?:set|change|update)\s+(.+?)\s+'
      r'(?:estimated duration|duration|time estimate)\s+to\s+(\d+)\s*'
      r'(minutes?|mins?|hours?|hrs?)[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (durationMatch != null) {
      final value = int.parse(durationMatch.group(2)!);
      final unit = durationMatch.group(3)!.toLowerCase();
      final minutes = unit.startsWith('h') ? value * 60 : value;

      return _changeTaskDuration(durationMatch.group(1)!.trim(), minutes);
    }

    if (normalized == 'help' ||
        normalized.contains('what can you do') ||
        normalized.contains('how do i use you')) {
      return 'Here is what I can do right now:\n\n'
          '• Show my pending tasks\n'
          '• Create a task called Study Physics\n'
          '• Mark Study Physics as completed\n'
          '• What should I do next?\n\n'
          'These commands run locally using your saved Vortex tasks.';
    }

    if (RegExp(
      r'^(?:what am i working on|what am i currently working on|show my in-progress tasks|show tasks in progress)[?.!]*$',
      caseSensitive: false,
    ).hasMatch(text.trim())) {
      return _listInProgressTasks();
    }

    return 'I am using Vortex AI’s free local command engine, not a '
        'connected generative AI model yet. Try “help” to see the commands '
        'I currently understand.';
  }

  void _clearPendingTaskSelections() {
    _pendingCompletionChoiceIds = null;
    _pendingStartChoiceIds = null;
  }

  bool _isGreeting(String text) {
    return RegExp(
      r'^(hello|hi|hey|good morning|good afternoon|good evening)[!. ]*$',
    ).hasMatch(text);
  }

  bool _asksForPendingTasks(String text) {
    return RegExp(
      r'\b(?:pending tasks|outstanding tasks|show my tasks|'
      r'list my tasks|show tasks|list tasks|all my tasks|'
      r'my to-do list|my todo list|what tasks do i have|'
      r'what are my tasks|show me my tasks|'
      r'what do i need to do|organize my tasks|'
      r'organise my tasks|what.s on my plate|'
      r'whats on my plate|what needs doing|'
      r'im swamped today|i am swamped today|'
      r'show me what i still need to do)\b|'
      r'what.s left on my list|'
      r'whats left on my list',
    ).hasMatch(text);
  }

  bool _asksWhatToDoNext(String text) {
    return text.contains('what should i do next') ||
        text.contains('what do i do next') ||
        text.contains('what should i work on') ||
        text.contains('what do i work on') ||
        text.contains('what to work on') ||
        text.contains('what is my next task') ||
        text.contains("what's my next task") ||
        text.contains('whats my next task') ||
        text.contains('next task') ||
        text.contains('recommend a task') ||
        text.contains('recommend my next task') ||
        text.contains('help me decide what to do') ||
        text.contains('help me decide what to work on') ||
        text.contains('which task should i start') ||
        text.contains('which task should i do') ||
        text.contains('which task is most important') ||
        text.contains('what is most important') ||
        text.contains("what's most important") ||
        text.contains('whats most important');
  }

  bool _asksForQuickTask(String text) {
    return text.contains('something quick') ||
        text.contains('something short') ||
        text.contains('a quick task') ||
        text.contains('a short task') ||
        text.contains('quick task') ||
        text.contains('short task') ||
        text.contains('quick thing to do') ||
        text.contains('something easy to do');
  }

  bool _asksForMostUrgentTask(String text) {
    return text.contains('most urgent task') ||
        text.contains('most urgent') ||
        text.contains('highest priority task') ||
        text.contains('highest priority') ||
        text.contains('most important task') ||
        text.contains('which task is most important');
  }

  bool _asksForAvailableTimeRecommendation(String text) {
    return text.contains('what can i do') ||
        text.contains('what should i do') ||
        text.contains('find a task') ||
        text.contains('recommend a task') ||
        text.contains('what can i study') ||
        text.contains('what can i work on') ||
        text.contains('task i can finish') ||
        text.contains('to spare') ||
        text.contains('minutes available') ||
        text.contains('hours available') ||
        text.contains('hour available') ||
        text.contains('what can i finish in') ||
        text.contains('i have an hour') ||
        text.contains('i have a hour') ||
        text.contains('i have two hours') ||
        text.contains('i have one hour');
  }

  int? _extractAvailableMinutes(String text) {
    final normalized = text.toLowerCase();

    // Check 90 minutes before matching half an hour.
    if (RegExp(r'\ban?\s+hour\s+and\s+a\s+half\b').hasMatch(normalized) ||
        RegExp(r'\ban?\s+hour\s+and\s+half\b').hasMatch(normalized)) {
      return 90;
    }

    if (RegExp(r'\bhalf\s+an?\s+hour\b').hasMatch(normalized) ||
        RegExp(r'\bhalf\s+hour\b').hasMatch(normalized)) {
      return 30;
    }

    // Combined hour expressions.
    if (RegExp(r'\bhalf\s+an?\s+hour\b').hasMatch(normalized) ||
        RegExp(r'\bhalf\s+hour\b').hasMatch(normalized)) {
      return 30;
    }

    if (RegExp(r'\ban?\s+hour\s+and\s+a\s+half\b').hasMatch(normalized) ||
        RegExp(r'\ban?\s+hour\s+and\s+half\b').hasMatch(normalized)) {
      return 90;
    }

    const numberWords = <String, int>{
      'a': 1,
      'an': 1,
      'one': 1,
      'two': 2,
      'three': 3,
      'four': 4,
      'five': 5,
      'six': 6,
      'seven': 7,
      'eight': 8,
      'nine': 9,
      'ten': 10,
      'eleven': 11,
      'twelve': 12,
      'thirteen': 13,
      'fourteen': 14,
      'fifteen': 15,
      'sixteen': 16,
      'seventeen': 17,
      'eighteen': 18,
      'nineteen': 19,
      'twenty': 20,
      'thirty': 30,
      'forty': 40,
      'fifty': 50,
      'sixty': 60,
      'seventy': 70,
      'eighty': 80,
      'ninety': 90,
    };

    int? parseNumberWords(String words) {
      final parts = words.split('-');
      if (parts.length == 1) {
        return numberWords[parts.first];
      }

      if (parts.length == 2) {
        final tens = numberWords[parts[0]];
        final units = numberWords[parts[1]];

        if (tens != null &&
            tens >= 20 &&
            tens % 10 == 0 &&
            units != null &&
            units >= 1 &&
            units <= 9) {
          return tens + units;
        }
      }

      return null;
    }

    final combined = RegExp(
      r'\b(an?|one|two|three|four|five|six|seven|eight|nine|ten|'
      r'eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|'
      r'eighteen|nineteen|twenty(?:-[a-z]+)?|thirty(?:-[a-z]+)?|'
      r'forty(?:-[a-z]+)?|fifty(?:-[a-z]+)?|sixty(?:-[a-z]+)?|'
      r'seventy(?:-[a-z]+)?|eighty(?:-[a-z]+)?|ninety(?:-[a-z]+)?)'
      r'\s+hours?\s+and\s+'
      r'([a-z]+(?:-[a-z]+)?)\s+minutes?\b',
    ).firstMatch(normalized);

    if (combined != null) {
      final hourWord = combined.group(1)!.replaceFirst('a ', '');
      final minuteWord = combined.group(2)!;

      final hours = parseNumberWords(hourWord);
      final minutes = parseNumberWords(minuteWord);

      if (hours != null && minutes != null) {
        return hours * 60 + minutes;
      }
    }

    final wordMatch = RegExp(
      r'\b([a-z]+(?:-[a-z]+)?)\s+(minutes?|mins?|hours?|hrs?)\b',
    ).firstMatch(normalized);

    if (wordMatch != null) {
      final amount = parseNumberWords(wordMatch.group(1)!);
      if (amount != null && amount > 0) {
        final unit = wordMatch.group(2)!;
        return unit.startsWith('hour') || unit.startsWith('hr')
            ? amount * 60
            : amount;
      }
    }

    final digitMatch = RegExp(r'(\d+)\s*(minutes?|mins?|hours?|hrs?)\b')
        .firstMatch(normalized);

    if (digitMatch == null) return null;

    final amount = int.tryParse(digitMatch.group(1)!);
    if (amount == null || amount <= 0) return null;

    final unit = digitMatch.group(2)!;
    return unit.startsWith('hour') || unit.startsWith('hr')
        ? amount * 60
        : amount;
  }

  String _recommendTaskForAvailableTime(
    int availableMinutes, {
    bool beforeClass = false,
  }) {
    final tasks =
        _taskRepository.tasks
            .where(
              (task) =>
                  task.status == TaskStatus.pending &&
                  task.estimatedMinutes <= availableMinutes,
            )
            .toList()
          ..sort((a, b) {
            if (beforeClass) {
              // Before class, prefer shorter tasks that can be finished comfortably.
              final durationComparison = a.estimatedMinutes.compareTo(
                b.estimatedMinutes,
              );

              if (durationComparison != 0) {
                return durationComparison;
              }
            }

            // Otherwise, preserve the existing priority/deadline ordering.
            return _compareTasks(a, b);
          });

    if (tasks.isEmpty) {
      return 'You have no pending tasks estimated to fit within '
          '$availableMinutes minutes.';
    }

    final task = tasks.first;

    final context = beforeClass
        ? 'With $availableMinutes minutes available before class, I recommend'
        : 'With $availableMinutes minutes available, I recommend';

    return '$context "${task.title}". It has ${task.priority.name} priority '
        'and should take about ${task.estimatedMinutes} minutes.';
  }

  bool _asksAboutUpcomingDeadlines(String text) {
    return text.contains('upcoming deadline') ||
        text.contains('deadlines are coming up') ||
        text.contains('deadline is coming up') ||
        text.contains('tasks due soon') ||
        text.contains('due soon') ||
        text.contains('what is due today') ||
        text.contains("what's due today") ||
        text.contains('tasks due today') ||
        text.contains('due before tomorrow');
  }

  String _listUpcomingDeadlines() {
    final now = DateTime.now();

    final tasks =
        _taskRepository.tasks
            .where(
              (task) =>
                  task.status == TaskStatus.pending &&
                  task.deadline != null &&
                  !task.deadline!.isBefore(now),
            )
            .toList()
          ..sort((a, b) => a.deadline!.compareTo(b.deadline!));

    if (tasks.isEmpty) {
      return 'You have no upcoming deadlines for pending tasks.';
    }

    final buffer = StringBuffer('Here are your upcoming deadlines:\n');

    for (final task in tasks) {
      buffer.writeln('- "${task.title}" — due ${task.deadline!.toLocal()}.');
    }

    return buffer.toString().trim();
  }

  String _recommendMostUrgentTask() {
    final tasks =
        _taskRepository.tasks
            .where((task) => task.status == TaskStatus.pending)
            .toList()
          ..sort(_compareTasks);

    if (tasks.isEmpty) {
      return 'You have no pending tasks to recommend as most urgent. '
          'Create a task whenever you are ready.';
    }

    final task = tasks.first;
    final deadlineText = task.deadline == null
        ? ''
        : ' Its deadline is ${task.deadline!.toLocal()}.';

    return 'Your most urgent pending task is "${task.title}". '
        'It has ${task.priority.name} priority and should take about '
        '${task.estimatedMinutes} minutes.$deadlineText';
  }

  String _listPendingTasks() {
    final tasks =
        _taskRepository.tasks
            .where(
              (task) =>
                  task.status == TaskStatus.pending ||
                  task.status == TaskStatus.inProgress,
            )
            .toList()
          ..sort(_compareTasks);

    if (tasks.isEmpty) {
      return 'You have no pending tasks right now. Nice work! '
          'You can create one by saying “Create a task called Study Physics”.';
    }

    final lines = tasks
        .map((task) {
          final status = task.status == TaskStatus.inProgress
              ? 'In progress'
              : 'Pending';
          return '• ${task.title} — $status '
              '(${task.estimatedMinutes} min, ${task.priority.name} priority)';
        })
        .join('\n');

    return 'Here are your outstanding tasks:\n\n$lines';
  }

  String _listInProgressTasks() {
    final tasks =
        _taskRepository.tasks
            .where((task) => task.status == TaskStatus.inProgress)
            .toList()
          ..sort(_compareTasks);

    if (tasks.isEmpty) {
      return 'There are no tasks currently in progress.';
    }

    final taskList = tasks.map((task) => '• ${task.title}').join('\n');

    return 'You are currently working on:\n\n$taskList';
  }

  Future<String> _createTask(
    String title, {
    int estimatedMinutes = 30,
    DateTime? deadline,
    TaskPriority priority = TaskPriority.medium,
  }) async {
    final cleanTitle = title.replaceFirst(RegExp(r'[.!?]+$'), '').trim();

    if (cleanTitle.isEmpty) {
      return 'Please provide a title for your new task.';
    }

    final existing = _taskRepository.tasks.where(
      (task) => task.title.toLowerCase() == cleanTitle.toLowerCase(),
    );

    if (existing.isNotEmpty) {
      return 'A task named "$cleanTitle" already exists. '
          'You can use its existing task instead.';
    }

    final task = Task(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: cleanTitle,
      estimatedMinutes: estimatedMinutes,
      deadline: deadline,
      priority: priority,
      createdAt: DateTime.now(),
    );

    await _taskRepository.addTask(task);

    final deadlineMessage = deadline == null
        ? ''
        : ' Deadline: ${deadline.year}-${deadline.month.toString().padLeft(2, '0')}-${deadline.day.toString().padLeft(2, '0')}.';

    return 'Task created and saved: "$cleanTitle". '
        'Estimated duration: $estimatedMinutes minutes.'
        '$deadlineMessage '
        'It is now in your pending tasks.';
  }

  Future<String> _completeTask(String title) async {
    final task = _findTask(title);

    if (task == null) {
      final query = title.toLowerCase().trim();
      final matches = _taskRepository.tasks
          .where((task) => task.title.toLowerCase().contains(query))
          .toList();

      if (matches.length > 1) {
        final uniqueTitles = matches
            .map((task) => task.title.toLowerCase().trim())
            .toSet();

        if (uniqueTitles.length == 1) {
          return 'I could not find a task named "$title" or identify one '
              'unique match. Check the title and try again.';
        }

        _pendingCompletionChoiceIds = matches.map((task) => task.id).toList();

        final taskNames = matches.map((task) => '- ${task.title}').join('\n');

        return 'I found multiple matching tasks. Which one did you '
            'finish?\n\n$taskNames';
      }

      return 'I could not find a task named "$title" or identify one '
          'unique match. Check the title and try again.';
    }

    if (task.status == TaskStatus.completed) {
      return '"${task.title}" is already completed.';
    }

    await _taskRepository.completeTask(task.id);

    return 'Done! "${task.title}" has been marked as completed.';
  }

  Task? _findPartialMatch(List<Task> tasks, String query) {
    final normalizedQuery = query.toLowerCase().trim();

    final matches = tasks
        .where((task) => task.title.toLowerCase().contains(normalizedQuery))
        .toList();

    // Avoid updating the wrong task when multiple titles match.
    return matches.length == 1 ? matches.first : null;
  }

  bool _asksForCompletedTasks(String text) {
    return text.contains('completed tasks') ||
        text.contains('finished tasks') ||
        text.contains('done tasks') ||
        text.contains('show completed') ||
        text.contains('list completed');
  }

  String _listCompletedTasks() {
    final tasks =
        _taskRepository.tasks
            .where((task) => task.status == TaskStatus.completed)
            .toList()
          ..sort(_compareTasks);

    if (tasks.isEmpty) {
      return 'You have no completed tasks yet.';
    }

    return 'Here are your completed tasks:\n\n${tasks.map((task) => '• ${task.title}').join('\n')}';
  }

  Task? _findTask(String title) {
    final query = title.trim().toLowerCase();

    if (query.isEmpty) return null;

    final tasks = _taskRepository.tasks;

    final exactMatches = tasks.where(
      (task) => task.title.toLowerCase() == query,
    );

    if (exactMatches.length == 1) return exactMatches.first;
    if (exactMatches.length > 1) return null;

    return _findPartialMatch(tasks, query);
  }

  String _getTaskStatus(String title) {
    final task = _findTask(title);

    if (task == null) {
      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    final status = switch (task.status) {
      TaskStatus.pending => 'pending',
      TaskStatus.inProgress => 'in progress',
      TaskStatus.completed => 'completed',
      TaskStatus.missed => 'missed',
    };

    return '"${task.title}" is currently $status.';
  }

  Future<String> _startTask(String title) async {
    final task = _findTask(title);

    if (task == null) {
      final query = title.toLowerCase().trim();

      if (query.isNotEmpty) {
        final matches = _taskRepository.tasks.where((task) {
          final matchesTitle = task.title.toLowerCase().contains(query);
          final canBeStarted =
              task.status == TaskStatus.pending ||
              task.status == TaskStatus.inProgress;

          return matchesTitle && canBeStarted;
        }).toList();

        if (matches.length > 1) {
          _pendingStartChoiceIds = matches.map((task) => task.id).toList();

          final taskNames = matches
              .asMap()
              .entries
              .map((entry) => '${entry.key + 1}. ${entry.value.title}')
              .join('\n');

          return 'I found multiple matching tasks. Which one would you '
              'like to start?\n\n$taskNames';
        }
      }

      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    if (task.status == TaskStatus.completed) {
      return '"${task.title}" is already completed. Reopen it first if needed.';
    }

    if (task.status == TaskStatus.inProgress) {
      return '"${task.title}" is already in progress.';
    }

    await _taskRepository.startTask(task.id);

    return 'Started "${task.title}". Good luck!';
  }

  Future<String> _reopenTask(String title) async {
    final task = _findTask(title);

    if (task == null) {
      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    if (task.status == TaskStatus.pending) {
      return '"${task.title}" is already pending.';
    }

    await _taskRepository.reopenTask(task.id);

    return '"${task.title}" has been reopened and is now pending.';
  }

  Future<String> _renameTask(String oldTitle, String newTitle) async {
    final task = _findTask(oldTitle);
    final cleanTitle = newTitle.replaceFirst(RegExp(r'[.!?]+$'), '').trim();

    if (task == null) {
      return 'I could not identify one matching task named "$oldTitle". '
          'Please check the title and try again.';
    }

    if (cleanTitle.isEmpty) {
      return 'Please provide a new title for the task.';
    }

    final duplicate = _taskRepository.tasks.any(
      (other) =>
          other.id != task.id &&
          other.title.toLowerCase() == cleanTitle.toLowerCase(),
    );

    if (duplicate) {
      return 'A task named "$cleanTitle" already exists.';
    }

    if (task.title == cleanTitle) {
      return 'The task already has that title.';
    }

    await _taskRepository.updateTask(task.copyWith(title: cleanTitle));

    return 'Renamed "${task.title}" to "$cleanTitle".';
  }

  Future<String> _changeTaskPriority(String title, String priorityName) async {
    final task = _findTask(title);

    if (task == null) {
      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    final priority = TaskPriority.values.firstWhere(
      (value) => value.name == priorityName,
    );

    if (task.priority == priority) {
      return '"${task.title}" already has ${priority.name} priority.';
    }

    await _taskRepository.updateTask(task.copyWith(priority: priority));

    return 'Updated "${task.title}" to ${priority.name} priority.';
  }

  Future<String> _listTasksByPriority(String priorityName) async {
    final matchingTasks = _taskRepository.tasks
        .where((task) => task.priority.name == priorityName)
        .toList();

    if (matchingTasks.isEmpty) {
      return 'You do not have any $priorityName priority tasks.';
    }

    final taskList = matchingTasks.map((task) => '• ${task.title}').join('\n');

    return 'Your $priorityName priority tasks:\n$taskList';
  }

  Future<String> _listTasksByPriorityAndStatus(
    String priorityName, {
    TaskStatus? status,
    bool excludeCompleted = false,
  }) async {
    final matchingTasks = _taskRepository.tasks.where((task) {
      if (task.priority.name != priorityName) {
        return false;
      }

      if (status != null && task.status != status) {
        return false;
      }

      if (excludeCompleted && task.status == TaskStatus.completed) {
        return false;
      }

      return true;
    }).toList();

    if (matchingTasks.isEmpty) {
      return 'You do not have any matching $priorityName priority tasks.';
    }

    final taskList = matchingTasks.map((task) => '• ${task.title}').join('\n');

    return 'Your $priorityName priority tasks:\n$taskList';
  }

  Future<String> _removeTaskDeadline(String title) async {
    final task = _findTask(title);

    if (task == null) {
      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    if (task.deadline == null) {
      return '"${task.title}" does not have a deadline to remove.';
    }

    await _taskRepository.updateTask(task.copyWith(clearDeadline: true));

    return 'Removed the deadline for "${task.title}".';
  }

  Future<String> _setTaskDeadline(String title, String datePhrase) async {
    final task = _findTask(title);

    if (task == null) {
      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    final now = DateTime.now();
    final phrase = datePhrase
        .trim()
        .replaceFirst(RegExp(r'[.!?]+$'), '')
        .trim()
        .toLowerCase();

    DateTime? deadline;

    if (phrase == 'today') {
      deadline = DateTime(now.year, now.month, now.day);
    } else if (phrase == 'tomorrow') {
      final tomorrow = now.add(const Duration(days: 1));
      deadline = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
    } else {
      final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$')
          .firstMatch(phrase);

      final monthMatch = RegExp(
        r'^(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|'
        r'may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|'
        r'oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s+'
        r'(\d{1,2})(?:,?\s+(\d{4}))?$',
      ).firstMatch(phrase);

      if (isoMatch != null) {
        final year = int.parse(isoMatch.group(1)!);
        final month = int.parse(isoMatch.group(2)!);
        final day = int.parse(isoMatch.group(3)!);

        if (month >= 1 && month <= 12) {
          final candidate = DateTime(year, month, day);

          if (candidate.year == year &&
              candidate.month == month &&
              candidate.day == day) {
            deadline = candidate;
          }
        }
      } else if (monthMatch != null) {
        const monthNames = <String, int>{
          'jan': 1,
          'january': 1,
          'feb': 2,
          'february': 2,
          'mar': 3,
          'march': 3,
          'apr': 4,
          'april': 4,
          'may': 5,
          'jun': 6,
          'june': 6,
          'jul': 7,
          'july': 7,
          'aug': 8,
          'august': 8,
          'sep': 9,
          'september': 9,
          'oct': 10,
          'october': 10,
          'nov': 11,
          'november': 11,
          'dec': 12,
          'december': 12,
        };

        final month = monthNames[monthMatch.group(1)!];
        final day = int.parse(monthMatch.group(2)!);
        final suppliedYear = monthMatch.group(3);

        if (month != null) {
          final year = suppliedYear == null
              ? now.year
              : int.parse(suppliedYear);
          final candidate = DateTime(year, month, day);

          if (candidate.year == year &&
              candidate.month == month &&
              candidate.day == day) {
            deadline = candidate;

            if (suppliedYear == null &&
                deadline.isBefore(DateTime(now.year, now.month, now.day))) {
              deadline = DateTime(year + 1, month, day);
            }
          }
        }
      }
    }

    if (deadline == null) {
      return 'I could not understand the deadline "$datePhrase". '
          'Try "tomorrow", "October 25", or "2026-10-25".';
    }

    await _taskRepository.updateTask(task.copyWith(deadline: deadline));

    final formattedDate =
        '${deadline.year.toString().padLeft(4, '0')}-'
        '${deadline.month.toString().padLeft(2, '0')}-'
        '${deadline.day.toString().padLeft(2, '0')}';

    return 'Set the deadline for "${task.title}" to $formattedDate.';
  }

  Future<String> _changeTaskDuration(String title, int minutes) async {
    final task = _findTask(title);

    if (task == null) {
      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    if (minutes < 1 || minutes > 1440) {
      return 'Please choose a duration between 1 and 1440 minutes.';
    }

    if (task.estimatedMinutes == minutes) {
      return '"${task.title}" is already estimated at $minutes minutes.';
    }

    await _taskRepository.updateTask(task.copyWith(estimatedMinutes: minutes));

    return 'Updated "${task.title}" duration to $minutes minutes.';
  }

  String _recommendNextTask() {
    final tasks =
        _taskRepository.tasks
            .where((task) => task.status == TaskStatus.pending)
            .toList()
          ..sort(_compareTasks);

    if (tasks.isEmpty) {
      return 'You have no pending tasks to recommend. '
          'Create a task whenever you are ready.';
    }

    final task = tasks.first;
    final now = DateTime.now();

    final isOverdue = task.deadline != null && task.deadline!.isBefore(now);

    final deadlineText = task.deadline == null
        ? ''
        : isOverdue
        ? ' This task is overdue. Its deadline was '
              '${task.deadline!.toLocal()}.'
        : ' Its deadline is ${task.deadline!.toLocal()}.';

    return 'I recommend starting with "${task.title}". '
        'It has ${task.priority.name} priority and should take about '
        '${task.estimatedMinutes} minutes.$deadlineText';
  }

  String _recommendQuickTask() {
    final tasks =
        _taskRepository.tasks
            .where((task) => task.status == TaskStatus.pending)
            .toList()
          ..sort((a, b) {
            // Prefer the task that takes the least time.
            final durationComparison = a.estimatedMinutes.compareTo(
              b.estimatedMinutes,
            );

            // If durations are equal, use the existing priority/deadline rules.
            if (durationComparison != 0) {
              return durationComparison;
            }

            return _compareTasks(a, b);
          });

    if (tasks.isEmpty) {
      return 'You have no pending tasks to recommend right now. '
          'Create a task whenever you are ready.';
    }

    final task = tasks.first;

    return 'For something quick, I recommend "${task.title}". '
        'It has ${task.priority.name} priority and should take about '
        '${task.estimatedMinutes} minutes.';
  }

  int _compareTasks(Task a, Task b) {
    final now = DateTime.now();

    final aIsOverdue = a.deadline != null && a.deadline!.isBefore(now);

    final bIsOverdue = b.deadline != null && b.deadline!.isBefore(now);

    if (aIsOverdue && !bIsOverdue) {
      return -1;
    }

    if (!aIsOverdue && bIsOverdue) {
      return 1;
    }
    int priorityRank(TaskPriority priority) {
      switch (priority) {
        case TaskPriority.urgent:
          return 0;
        case TaskPriority.high:
          return 1;
        case TaskPriority.medium:
          return 2;
        case TaskPriority.low:
          return 3;
      }
    }

    final priorityComparison = priorityRank(a.priority)
        .compareTo(priorityRank(b.priority));

    if (priorityComparison != 0) {
      return priorityComparison;
    }

    if (a.deadline != null && b.deadline != null) {
      return a.deadline!.compareTo(b.deadline!);
    }

    if (a.deadline != null) return -1;
    if (b.deadline != null) return 1;

    return a.createdAt.compareTo(b.createdAt);
  }
}
