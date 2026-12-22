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
import 'widgets/table_page.dart';

/// First screen of the app: the person chooses French or English, written in both, before anything else.
class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key, this.next = '/'});

  /// Where to go once chosen (the page the person was opening).
  final String next;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return TablePage(
      photo: 'assets/photos/thieboudienne.jpg',
      share: 0.46,
      over: const Align(
        alignment: Alignment.centerLeft,
        child: BrandMark(size: 48, color: Colors.white),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Choisis ta langue', style: theme.textTheme.displaySmall),
          const SizedBox(height: 2),
          Text('Choose your language', style: theme.textTheme.titleLarge?.copyWith(color: context.palette.muted)),
          const SizedBox(height: 22),
          for (final (lang, line) in [(Lang.fr, 'Bon appétit !'), (Lang.en, 'Enjoy your meal!')])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _Choice(
                title: lang.name,
                subtitle: line,
                onTap: () async {
                  unawaited(HapticFeedback.selectionClick());
                  ref.read(analyticsProvider).log('langue_choisie', {'langue': lang.code});
                  await ref.read(languageProvider.notifier).choose(lang);
                  if (context.mounted) context.go(next);
                },
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'Tu pourras la changer dans ton profil.\nYou can change it in your profile.',
            style: theme.textTheme.bodySmall?.copyWith(color: context.palette.muted),
          ),
        ],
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
    return Pressable(
      child: Card(
        margin: EdgeInsets.zero,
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
      ),
    );
  }
}
