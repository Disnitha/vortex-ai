import 'package:flutter/material.dart';

import '../../core/services/onboarding_repository.dart';
import '../../core/theme/app_colors.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.repository,
    required this.onComplete,
  });

  final OnboardingStore repository;
  final VoidCallback onComplete;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();

  int _currentPage = 0;
  bool _isSaving = false;

  static const List<_OnboardingPage> _pages = [
    _OnboardingPage(
      icon: Icons.auto_awesome_rounded,
      title: 'Make every day count',
      description:
          'Bring your tasks, priorities, and daily plans together '
          'in one place. Take control of your time with Vortex AI.',
      highlights: [
        'Organise everything in one place',
        'Set priorities and deadlines',
        'Track your daily progress',
      ],
    ),
    _OnboardingPage(
      icon: Icons.calendar_month_rounded,
      title: 'Turn tasks into a plan',
      description:
          'Vortex AI helps arrange your tasks into a practical '
          'daily schedule based on their priorities and deadlines.',
      highlights: [
        'Generate daily schedules',
        'Manage your calendar',
        'Protect time for important work',
      ],
    ),
    _OnboardingPage(
      icon: Icons.bolt_rounded,
      title: 'Stay focused and in control',
      description:
          'Build better work habits with focus sessions, breaks, '
          'and reminders that help you stay on track.',
      highlights: [
        'Manage focus and break sessions',
        'Receive useful reminders',
        'See your productivity progress',
      ],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      await widget.repository.markCompleted();

      if (!mounted) return;

      widget.onComplete();
    } catch (error) {
      debugPrint('ONBOARDING SAVE ERROR: $error');
      if (!mounted) return;

      setState(() => _isSaving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your preferences. Please try again.'),
        ),
      );
    }
  }

  Future<void> _next() async {
    if (_currentPage == _pages.length - 1) {
      await _finish();
      return;
    }

    await _pageController.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'VORTEX AI',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                          color: AppColors.primaryLight,
                        ),
                      ),
                      TextButton(
                        key: const ValueKey('onboarding-skip'),
                        onPressed: _isSaving ? null : _finish,
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: _pages.length,
                      onPageChanged: (index) {
                        setState(() => _currentPage = index);
                      },
                      itemBuilder: (context, index) {
                        final item = _pages[index];

                        return LayoutBuilder(
                          builder: (context, constraints) {
                            return SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 150,
                                      height: 150,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [
                                            AppColors.primaryDark,
                                            AppColors.primary,
                                          ],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        borderRadius: BorderRadius.circular(40),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppColors.primary.withValues(
                                              alpha: 0.25,
                                            ),
                                            blurRadius: 35,
                                            spreadRadius: 2,
                                          ),
                                        ],
                                      ),
                                      child: Icon(
                                        item.icon,
                                        color: Colors.white,
                                        size: 72,
                                      ),
                                    ),
                                    const SizedBox(height: 48),
                                    Text(
                                      item.title,
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      item.description,
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                            height: 1.6,
                                          ),
                                    ),
                                    const SizedBox(height: 32),
                                    ...item.highlights.map(
                                      (highlight) => Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 9,
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.check_circle_rounded,
                                              color: AppColors.cyan,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Text(
                                                highlight,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _pages.length,
                      (index) => AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: index == _currentPage ? 25 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: index == _currentPage
                              ? AppColors.primaryLight
                              : AppColors.darkBorder,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: ValueKey(
                        _currentPage == _pages.length - 1
                            ? 'onboarding-get-started'
                            : 'onboarding-next',
                      ),
                      onPressed: _isSaving ? null : _next,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 17),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _currentPage == _pages.length - 1
                                  ? 'Get Started'
                                  : 'Continue',
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingPage {
  const _OnboardingPage({
    required this.icon,
    required this.title,
    required this.description,
    required this.highlights,
  });

  final IconData icon;
  final String title;
  final String description;
  final List<String> highlights;
}
