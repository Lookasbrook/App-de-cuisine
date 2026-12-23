import 'package:flutter/material.dart';

import '../../app/l10n/lang.dart';
import '../../core/widgets/ui.dart';
import '../admin/data/contribution_repository.dart';

/// What a cook reads once her words have left, here and at the top of her Studio.
String receivedText(BuildContext context) => context.t(
  'Bien reçu\u00A0! Nous traitons tes infos pour enrichir l’assistant.',
  'Got it! We’re working through what you sent to improve the assistant.',
);

/// Where a contribution stands, in the cook's words.
class SentStatus extends StatelessWidget {
  const SentStatus(this.statut, {super.key});

  /// See [Contribution.statut].
  final String statut;

  @override
  Widget build(BuildContext context) => switch (statut) {
    Contribution.approved => MetaPill(
      icon: Icons.check,
      tone: PillTone.good,
      label: context.t('Validé et ajouté', 'Approved and added'),
    ),
    Contribution.refused => MetaPill(icon: Icons.edit_outlined, label: context.t('À revoir', 'To rework')),
    _ => MetaPill(
      icon: Icons.hourglass_empty,
      tone: PillTone.urgent,
      label: context.t('En attente de validation', 'Waiting for approval'),
    ),
  };
}

/// Says clearly that it is sent. True to go back to the Studio, always so without [keepGoing].
Future<bool> showSentDialog(BuildContext context, {bool keepGoing = false}) async {
  final back = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(context.t('C’est envoyé', 'It’s sent')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Text(receivedText(context), style: Theme.of(context).textTheme.bodyLarge),
          const SentStatus(Contribution.pending),
        ],
      ),
      actions: [
        if (keepGoing)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 56)),
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Continuer à raconter', 'Keep telling')),
          ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 56)),
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.t('Retour à mon Studio', 'Back to my studio')),
        ),
      ],
    ),
  );
  return back ?? !keepGoing;
}
