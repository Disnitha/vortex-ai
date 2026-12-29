import 'package:hive/hive.dart';

abstract class OnboardingStore {
  bool get isCompleted;

  Future<void> markCompleted();
}

class OnboardingRepository implements OnboardingStore {
  OnboardingRepository._();

  OnboardingRepository.forTesting(Box<dynamic> box) : _box = box;

  static final OnboardingRepository instance = OnboardingRepository._();

  static const String _boxName = 'app_preferences';
  static const String _completedKey = 'onboarding_completed';

  Box<dynamic>? _box;

  Future<void> init() async {
    if (_box != null && _box!.isOpen) return;

    _box = await Hive.openBox<dynamic>(_boxName);
  }

  @override
  bool get isCompleted {
    final box = _box;

    if (box == null || !box.isOpen) return false;

    return box.get(_completedKey) == true;
  }

  @override
  Future<void> markCompleted() async {
    final box = _box;

    if (box == null || !box.isOpen) {
      throw StateError(
        'OnboardingRepository must be initialized before saving.',
      );
    }

    await box.put(_completedKey, true);
  }
}
