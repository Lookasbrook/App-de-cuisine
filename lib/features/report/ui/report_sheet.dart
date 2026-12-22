import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/ui.dart';
import '../../../core/widgets/async_view.dart';
import '../../auth/auth_providers.dart';
import '../../recipe/domain/recipe.dart';
import '../data/report_repository.dart';

class ReportButton extends StatelessWidget {
  const ReportButton({super.key, required this.recipe, this.etape});

  final Recipe recipe;
  final int? etape;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () async {
      final sent = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _ReportSheet(recipe: recipe, etape: etape),
      );
      if (sent == true && context.mounted) showMessage(context, 'Merci. La cuisinière va regarder.');
    },
    icon: const Icon(Icons.flag_outlined),
    label: const Text('Signaler une erreur'),
  );
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.recipe, required this.etape});

  final Recipe recipe;
  final int? etape;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _message = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(reportRepositoryProvider)
          .send(ref.read(currentUidProvider), widget.recipe, message: _message.text.trim(), etape: widget.etape);
      ref.read(analyticsProvider).log('signalement_envoye', {'recette': widget.recipe.id});
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = Failure.from(error).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          spacing: 12,
          children: [
            IconBadge(
              icon: Icons.flag_outlined,
              background: context.palette.mangoSoft,
              foreground: context.palette.mangoInk,
              size: 44,
            ),
            Expanded(
              child: Text(
                widget.etape == null
                    ? 'Une erreur dans cette recette ?'
                    : 'Une erreur à l’étape ${widget.etape! + 1} ?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
        Text(
          'La personne qui s’occupe de cette cuisine lira ton message.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
        ),
        TextField(
          controller: _message,
          autofocus: true,
          minLines: 3,
          maxLines: 6,
          maxLength: 1000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Dis ce qui ne va pas', alignLabelWithHint: true),
          onChanged: (_) => setState(() {}),
        ),
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        FilledButton(
          onPressed: _busy || _message.text.trim().isEmpty ? null : _send,
          child: Text(_busy ? 'Envoi…' : 'Envoyer'),
        ),
      ],
    ),
  );
}
