import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/json.dart';
import '../../../core/widgets/async_view.dart';

typedef PhotoCredit = ({String file, String title, String author, String licence, String page});

/// Written by `tool/dish_photos.py` next to the photos themselves.
final photoCreditsProvider = FutureProvider.autoDispose<List<PhotoCredit>>((ref) async {
  final raw = jsonDecode(await rootBundle.loadString('assets/photos/credits.json'));
  return [
    for (final c in readMaps(raw))
      (
        file: readString(c['fichier']),
        title: readString(c['titre']),
        author: readString(c['auteur']),
        licence: readString(c['licence']),
        page: readString(c['page']),
      ),
  ];
});

/// Free licences ask for the author's name: here they are, with their photo.
class CreditsScreen extends ConsumerStatefulWidget {
  const CreditsScreen({super.key});

  @override
  ConsumerState<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends ConsumerState<CreditsScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('credits_vus');
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: context.palette.muted);
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Crédits des photos', 'Photo credits'))),
      body: PageBody(
        child: AsyncView(
          value: ref.watch(photoCreditsProvider),
          onRetry: () => ref.invalidate(photoCreditsProvider),
          builder: (credits) => credits.isEmpty
              ? MessageView(
                  icon: Icons.photo_library_outlined,
                  message: context.t('Aucune photo à créditer.', 'No photo to credit.'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  itemCount: credits.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Text(
                        context.t(
                          'Photos de Wikimedia Commons, sous licence libre, recadrées et ajustées en couleur. Merci à leurs auteurs. Certaines images sont créées par IA, en attendant les photos de nos cuisinières ; c’est écrit sous chacune.',
                          'Photos from Wikimedia Commons under free licences, cropped and colour-adjusted. Thanks to their authors. Some pictures are made by AI until our cooks send theirs; each one says so.',
                        ),
                        style: Theme.of(context).textTheme.bodyMedium,
                      );
                    }
                    final c = credits[index - 1];
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 14,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.asset(
                            'assets/photos/${c.file}',
                            width: 72,
                            height: 72,
                            cacheWidth: 216,
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) => const SizedBox.square(dimension: 72),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.author, style: Theme.of(context).textTheme.titleSmall),
                              Text('${c.title} · ${c.licence}', style: muted),
                              if (c.page.isNotEmpty) SelectableText(c.page, style: muted, maxLines: 2),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }
}
