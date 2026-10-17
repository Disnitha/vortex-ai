
import 'package:flutter/material.dart';

import '../../core/services/interval_settings_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../models/interval_settings.dart';

class IntervalSettingsScreen extends StatefulWidget {
  const IntervalSettingsScreen({super.key});

  @override
  State<IntervalSettingsScreen> createState() =>
      _IntervalSettingsScreenState();
}

class _IntervalSettingsScreenState
    extends State<IntervalSettingsScreen> {
  final _repository = IntervalSettingsRepository.instance;

  late IntervalSettings _settings;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _settings = _repository.settings;
  }

  Future<void> _saveSettings(IntervalSettings updated) async {
    setState(() {
      _settings = updated;
      _saving = true;
    });

    try {
      await _repository.saveSettings(updated);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Interval settings saved'),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save settings: $error'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }
  void _updateSliderSettings(IntervalSettings updated) {
    setState(() {
      _settings = updated;
    });
  }

  Future<void> _saveSliderSettings(IntervalSettings updated) async {
    await _saveSettings(updated);
  }

  Widget _durationSlider({
    required String title,
    required int value,
    required int min,
    required int max,
    required ValueChanged<int> onChanged,
    required ValueChanged<int> onChangeEnd,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  '$value min',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            Slider(
              value: value.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max - min,
              activeColor: AppColors.primary,
              inactiveColor: AppColors.primary.withValues(alpha: 0.25),
              thumbColor: AppColors.primaryLight,
              label: '$value minutes',
              onChanged: _saving
                  ? null
                  : (newValue) => onChanged(newValue.round()),
              onChangeEnd: _saving
                    ? null
                    : (newValue) => onChangeEnd(newValue.round()),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Interval Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Customize your focus sessions and breaks.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            title: const Text('Enable breaks'),
            subtitle: const Text(
              'Add rest periods between work sessions.',
            ),
            value: _settings.breaksEnabled,
            onChanged: _saving
                ? null
                : (enabled) => _saveSettings(
                      _settings.copyWith(breaksEnabled: enabled),
                    ),
          ),
          const SizedBox(height: 12),
          _durationSlider(
            title: 'Work session',
            value: _settings.workDurationMinutes,
            min: 15,
            max: 120,
            onChanged: (value) => _updateSliderSettings(
              _settings.copyWith(workDurationMinutes: value),
            ),
            onChangeEnd: (value) => _saveSliderSettings(
              _settings.copyWith(workDurationMinutes: value),
            ),
          ),
          _durationSlider(
            title: 'Short break',
            value: _settings.shortBreakMinutes,
            min: 1,
            max: 30,
            onChanged: (value) => _updateSliderSettings(
              _settings.copyWith(shortBreakMinutes: value),
            ),
            onChangeEnd: (value) => _saveSliderSettings(
              _settings.copyWith(shortBreakMinutes: value),
            ),
          ),
          _durationSlider(
            title: 'Long break',
            value: _settings.longBreakMinutes,
            min: 5,
            max: 60,
            onChanged: (value) => _updateSliderSettings(
              _settings.copyWith(longBreakMinutes: value),
            ),
            onChangeEnd: (value) => _saveSliderSettings(
            _settings.copyWith(longBreakMinutes: value),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sessions before long break',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    initialValue: _settings.sessionsBeforeLongBreak,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                    items: List.generate(6, (index) => index + 1)
                        .map(
                          (count) => DropdownMenuItem<int>(
                            value: count,
                            child: Text('$count sessions'),
                          ),
                        )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value == null) return;

                            _saveSettings(
                              _settings.copyWith(
                                sessionsBeforeLongBreak: value,
                              ),
                            );
                          },
                  ),
                ],
              ),
            ),
          ),
          if (_saving) ...[
            const SizedBox(height: 12),
            const Center(
              child: CircularProgressIndicator(),
            ),
          ],
        ],
      ),
    );
  }
}
