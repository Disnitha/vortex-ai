import 'package:hive/hive.dart';

import '../../models/interval_settings.dart';

class IntervalSettingsRepository {
  IntervalSettingsRepository._();

  static final IntervalSettingsRepository instance =
      IntervalSettingsRepository._();

  static const String _boxName = 'interval_settings';
  static const String _settingsKey = 'user_preferences';

  Box<dynamic>? _box;

  Future<void> init() async {
    if (_box != null && _box!.isOpen) {
      return;
    }

    _box = await Hive.openBox<dynamic>(_boxName);
  }

  IntervalSettings get settings {
    final box = _box;

    if (box == null || !box.isOpen) {
      return const IntervalSettings();
    }

    final savedSettings = box.get(_settingsKey);

    if (savedSettings is Map) {
      return IntervalSettings.fromMap(savedSettings);
    }

    return const IntervalSettings();
  }

  Future<void> saveSettings(IntervalSettings settings) async {
    final box = _box;

    if (box == null || !box.isOpen) {
      throw StateError(
        'IntervalSettingsRepository must be initialized before saving.',
      );
    }

    await box.put(_settingsKey, settings.toMap());
  }

  Future<void> resetSettings() async {
    await saveSettings(const IntervalSettings());
  }
}
