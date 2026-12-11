import 'dart:async';

typedef ScheduleRegenerator = Future<void> Function(
  Set<String> taskIds,
  DateTime selectedDate,
);

class AutomaticScheduleRegenerationCoordinator {
  AutomaticScheduleRegenerationCoordinator({
    required this._regenerate,
    isActive,
    this._onError,
  }) : _isActive = isActive ?? _alwaysActive;

  final ScheduleRegenerator _regenerate;
  final bool Function() _isActive;
  final void Function(Object error, StackTrace stackTrace)? _onError;

  final Set<String> _pendingTaskIds = {};

  DateTime? _pendingSelectedDate;
  Future<void>? _runningFuture;

  bool _isDisposed = false;
  bool _isRunning = false;

  bool get isRunning => _isRunning;
  bool get hasPendingChanges => _pendingTaskIds.isNotEmpty;

  static bool _alwaysActive() => true;

  void queueTaskChanges({
    required Set<String> taskIds,
    required DateTime selectedDate,
  }) {
    if (_isDisposed || taskIds.isEmpty || !_isActive()) return;

    _pendingTaskIds.addAll(taskIds);
    _pendingSelectedDate = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );

    _startIfNeeded();
  }

  void retry() {
    if (_isDisposed || !_isActive()) return;
    _startIfNeeded();
  }

  Future<void> waitUntilIdle() async {
    final future = _runningFuture;
    if (future != null) {
      await future;
    }
  }

  void _startIfNeeded() {
    if (_isRunning || _isDisposed || _pendingTaskIds.isEmpty) return;

    _isRunning = true;
    _runningFuture = _drainQueue();
  }

  Future<void> _drainQueue() async {
    try {
      while (!_isDisposed && _isActive() && _pendingTaskIds.isNotEmpty) {
        final taskIds = Set<String>.from(_pendingTaskIds);
        final selectedDate = _pendingSelectedDate;

        _pendingTaskIds.clear();

        if (selectedDate == null) continue;

        try {
          await _regenerate(taskIds, selectedDate);
        } catch (error, stackTrace) {
          // Restore failed changes, but do not retry automatically.
          _pendingTaskIds.addAll(taskIds);
          _onError?.call(error, stackTrace);
          break;
        }
      }
    } finally {
      _isRunning = false;
      _runningFuture = null;
    }
  }

  void dispose() {
    _isDisposed = true;
    _pendingTaskIds.clear();
    _pendingSelectedDate = null;
  }
}
