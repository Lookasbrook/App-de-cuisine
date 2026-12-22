import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../data/application_repository.dart';
import '../domain/application.dart';

class ContributeScreen extends ConsumerWidget {
  const ContributeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Ajoute les recettes de ton pays')),
    body: PageBody(
      child: AsyncView(
        value: ref.watch(myApplicationProvider),
        onRetry: () => ref.invalidate(myApplicationProvider),
        builder: (mine) => switch (mine?.status) {
          ApplicationStatus.pending => MessageView(
            icon: Icons.hourglass_empty,
            message: 'Ta candidature pour la cuisine « ${mine!.cuisine} » est arrivée. On te répond bientôt.',
            actions: [FilledButton(onPressed: () => context.go('/'), child: const Text('Retour à l’accueil'))],
          ),
          final status => _Form(previous: status),
        },
      ),
    ),
  );
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.previous});

  final ApplicationStatus? previous;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _country = TextEditingController();
  final _cuisine = TextEditingController();
  final _dish = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _country, _cuisine, _dish]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(applicationRepositoryProvider)
          .send(
            ref.read(currentUidProvider),
            Application(
              nom: _name.text.trim(),
              pays: _country.text.trim(),
              cuisine: _cuisine.text.trim(),
              exempleDePlat: _dish.text.trim(),
            ),
          );
      ref.read(analyticsProvider).log('candidature_envoyee');
    } catch (error) {
      if (mounted) setState(() => _error = Failure.from(error).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: context.palette.mangoSoft, borderRadius: BorderRadius.circular(20)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      IconBadge(
                        icon: Icons.public,
                        background: context.palette.mango,
                        foreground: context.palette.onMango,
                        size: 48,
                      ),
                      Text('Partage la cuisine de ton pays', style: theme.textTheme.headlineSmall),
                      Text(switch (widget.previous) {
                        ApplicationStatus.accepted =>
                          'Ta candidature est acceptée. Tu peux en proposer une pour une autre cuisine.',
                        ApplicationStatus.refused =>
                          'Ta dernière candidature n’a pas été retenue. Tu peux en envoyer une autre.',
                        _ => 'Tu cuisines les plats de ton pays ? Propose-toi pour les partager. Chaque recette portera ton nom.',
                      }, style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.mangoInk)),
                    ],
                  ),
                ),
                const SectionTitle('Toi'),
                _field(_name, 'Ton nom', 80, icon: Icons.person_outline),
                const SizedBox(height: 12),
                _field(_country, 'Ton pays', 80, icon: Icons.flag_outlined),
                const SectionTitle('Ta cuisine'),
                _field(_cuisine, 'La cuisine que tu connais', 80, icon: Icons.restaurant_menu),
                const SizedBox(height: 12),
                _field(_dish, 'Un plat que tu fais, et comment', 1000, lines: 5),
              ],
            ),
          ),
          BottomAction(
            above: _error == null
                ? null
                : Semantics(
                    liveRegion: true,
                    child: Text(_error!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
                  ),
            child: FilledButton(
              onPressed: _busy ? null : _send,
              child: Text(_busy ? 'Envoi…' : 'Envoyer ma candidature'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController controller, String label, int max, {int lines = 1, IconData? icon}) =>
      TextFormField(
        controller: controller,
        maxLength: max,
        minLines: lines,
        maxLines: lines,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: label,
          counterText: '',
          alignLabelWithHint: lines > 1,
          prefixIcon: icon == null ? null : Icon(icon),
        ),
        validator: (value) => (value ?? '').trim().isEmpty ? 'À remplir.' : null,
      );
}
