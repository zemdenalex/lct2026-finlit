import 'package:flutter/material.dart';

import '../../routes.dart';
import '../../theme.dart';

/// Onboarding — STUB.
///
/// The 13.09 call decided that the age is asked here and drives which scenario
/// the child gets (roughly up to 14 / 14+). The age gate itself is deliberately
/// NOT built yet: the ТЗ can still name its own age range, and rebuilding a gate
/// is cheaper than unpicking one that quietly spread through the app.
///
/// What this screen exists for today: to prove the app launches, is themed, and
/// can navigate. That is the whole job.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Финансовая грамотность',
                style: theme.textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Каркас приложения. Экран возраста и сценарии появятся после ТЗ.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).pushReplacementNamed(AppRoutes.home),
                child: const Text('Дальше'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
