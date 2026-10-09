
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:vortex_ai/core/services/interval_settings_repository.dart';
import 'package:vortex_ai/models/interval_settings.dart';

void main() {
  late Directory tempDirectory;

  final repository = IntervalSettingsRepository.instance;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'vortex_interval_settings_test_',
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

  group('IntervalSettingsRepository', () {
    test('returns defaults when no settings are saved', () {
      final settings = repository.settings;

      expect(settings.workDurationMinutes, 50);
      expect(settings.shortBreakMinutes, 10);
      expect(settings.longBreakMinutes, 30);
      expect(settings.sessionsBeforeLongBreak, 3);
      expect(settings.breaksEnabled, isTrue);
    });

    test('saves and loads custom settings', () async {
      const customSettings = IntervalSettings(
        workDurationMinutes: 45,
        shortBreakMinutes: 5,
        longBreakMinutes: 25,
        sessionsBeforeLongBreak: 4,
        breaksEnabled: false,
      );

      await repository.saveSettings(customSettings);

      final loadedSettings = repository.settings;

      expect(loadedSettings.workDurationMinutes, 45);
      expect(loadedSettings.shortBreakMinutes, 5);
      expect(loadedSettings.longBreakMinutes, 25);
      expect(loadedSettings.sessionsBeforeLongBreak, 4);
      expect(loadedSettings.breaksEnabled, isFalse);
    });

    test('resets settings to defaults', () async {
      await repository.saveSettings(
        const IntervalSettings(workDurationMinutes: 35),
      );

      await repository.resetSettings();

      expect(repository.settings.workDurationMinutes, 50);
      expect(repository.settings.shortBreakMinutes, 10);
      expect(repository.settings.longBreakMinutes, 30);
      expect(repository.settings.sessionsBeforeLongBreak, 3);
      expect(repository.settings.breaksEnabled, isTrue);
    });
  });
}