import 'package:flutter/material.dart';

import '../../../app/brand.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/widgets/ui.dart';

/// First screen of the app: the person chooses French or English, written in both, before anything else.
class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key, this.next = '/'});

  /// Where to go once chosen (the page the person was opening).
  final String next;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const DishPhoto(photo: 'assets/photos/cuisine-quebec.jpg', aspectRatio: 16 / 10, radius: 20),
                  const SizedBox(height: 28),
                  const Align(alignment: Alignment.centerLeft, child: BrandMark(size: 40)),
                  const SizedBox(height: 8),
                  Text('Choisis ta langue', style: theme.textTheme.headlineMedium),
                  Text(
                    'Choose your language',
                    style: theme.textTheme.titleMedium?.copyWith(color: context.palette.muted),
                  ),
                  const SizedBox(height: 24),
                  for (final (lang, line) in [(Lang.fr, 'Continuer en français'), (Lang.en, 'Continue in English')])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _Choice(
                        title: lang.name,
                        subtitle: line,
                        onTap: () async {
                          ref.read(analyticsProvider).log('langue_choisie', {'langue': lang.code});
                          await ref.read(languageProvider.notifier).choose(lang);
                          if (context.mounted) context.go(next);
                        },
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    'Tu pourras changer plus tard depuis l’accueil. · You can change it later from the home screen.',
                    style: theme.textTheme.bodySmall?.copyWith(color: context.palette.muted),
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

class _Choice extends StatelessWidget {
  const _Choice({required this.title, required this.subtitle, required this.onTap});

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleLarge),
                    Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted)),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward, color: context.palette.leaf),
            ],
          ),
        ),
      ),
    );
  }
}
