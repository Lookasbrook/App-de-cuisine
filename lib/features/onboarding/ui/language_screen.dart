import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/brand.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/widgets/pressable.dart';
import 'widgets/cook_scene.dart';
import 'widgets/table_page.dart';

/// First screen of the app: the person chooses French or English, written in both, before anything else.
class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key, this.next = '/'});

  /// Where to go once chosen (the page the person was opening).
  final String next;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = context.palette;
    return TablePage(
      share: 0.53,
      stage: const CookScene(act: CookAct.chop),
      over: Text(appName, style: theme.textTheme.headlineSmall?.copyWith(color: p.onHero)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Choisis ta langue', style: theme.textTheme.displaySmall?.copyWith(color: p.onHero)),
          const SizedBox(height: 4),
          Text('Choose your language', style: theme.textTheme.titleLarge?.copyWith(color: p.heroSub)),
          const SizedBox(height: 24),
          for (final lang in Lang.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _Choice(
                title: lang.name,
                onTap: () async {
                  unawaited(HapticFeedback.selectionClick());
                  ref.read(analyticsProvider).log('langue_choisie', {'langue': lang.code});
                  await ref.read(languageProvider.notifier).choose(lang);
                  if (context.mounted) context.go(next);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      child: Material(
        color: p.onHero.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 19, 18, 19),
            child: Row(
              children: [
                Expanded(
                  child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: p.onHero)),
                ),
                Icon(Icons.arrow_forward, color: p.mango),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
