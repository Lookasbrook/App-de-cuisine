import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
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
            actions: [FilledButton(onPressed: () => context.go('/'), child: const Text("Retour à l'accueil"))],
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
  Widget build(BuildContext context) => Form(
    key: _form,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(switch (widget.previous) {
            ApplicationStatus.accepted =>
              'Ta candidature est acceptée. Tu peux en proposer une pour une autre cuisine.',
            ApplicationStatus.refused => "Ta dernière candidature n'a pas été retenue. Tu peux en envoyer une autre.",
            _ => 'Tu cuisines les plats de ton pays ? Propose-toi pour les partager. Chaque recette portera ton nom.',
          }),
          _field(_name, 'Ton nom', 80),
          _field(_country, 'Ton pays', 80),
          _field(_cuisine, 'La cuisine que tu connais', 80),
          _field(_dish, 'Un plat que tu fais, et comment', 1000, lines: 4),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Envoi…' : 'Envoyer ma candidature')),
        ],
      ),
    ),
  );

  Widget _field(TextEditingController controller, String label, int max, {int lines = 1}) => TextFormField(
    controller: controller,
    maxLength: max,
    minLines: lines,
    maxLines: lines,
    decoration: InputDecoration(labelText: label, counterText: ''),
    validator: (value) => (value ?? '').trim().isEmpty ? 'À remplir.' : null,
  );
}
