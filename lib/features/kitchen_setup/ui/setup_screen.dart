import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/ui.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/feature_flags.dart';
import '../../../core/navigation.dart';
import '../../../core/widgets/async_view.dart';
import '../../auth/auth_providers.dart';
import '../../capture/data/photo_repository.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../kitchen/domain/kitchen.dart';
import '../../kitchen/ui/appliance_grid.dart';
import '../data/assistant_repository.dart';
import '../domain/assistant.dart';

/// Answers of the equipment question that are not appliances: nothing to picture.
const _plainChoices = {'aucun', 'autre'};

class SetupScreen extends ConsumerWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(context.t('Installer ma cuisine', 'Set up my kitchen'))),
    body: PageBody(
      child: AsyncView(
        value: ref.watch(kitchenProvider),
        onRetry: ref.retryKitchen,
        builder: (kitchen) => _Chat(kitchen),
      ),
    ),
  );
}

class _Chat extends ConsumerStatefulWidget {
  const _Chat(this.kitchen);

  final Kitchen kitchen;

  @override
  ConsumerState<_Chat> createState() => _ChatState();
}

class _ChatState extends ConsumerState<_Chat> {
  final _history = <({String text, bool mine})>[];
  final _text = TextEditingController();
  final _scroll = ScrollController();
  AssistantTurn? _question;
  Set<String> _selected = {};
  Failure? _failure;
  bool _busy = false;
  late Future<void> Function() _retry = _start;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('installation_commencee');
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _start() =>
      _run(() => ref.read(assistantRepositoryProvider).start(installationFrom(widget.kitchen.config)));

  Future<void> _answer(AssistantAnswer answer, String shown) {
    final question = _question!;
    _history
      ..add((text: question.message, mine: false))
      ..add((text: shown, mine: true));
    _text.clear();
    return _run(() async {
      final next = await ref.read(assistantRepositoryProvider).answer(question, answer);
      // The only write of the installation, right after the user confirmed the summary.
      if (question.step == 'verification' && next.step == 'contenu') {
        final config = configFrom(next.installation);
        await ref.read(kitchenRepositoryProvider).saveConfig(ref.read(currentUidProvider), config);
        ref.read(analyticsProvider).log('installation_confirmee', {'appareils': config.equipement.length});
      }
      if (question.step == 'confirmer_appareil' && next.step == 'encore_appareil') {
        final custom = '${question.proposedAppliance?['id']}'.startsWith('perso_');
        ref.read(analyticsProvider).log('appareil_ajoute', {'perso': custom ? 1 : 0});
      }
      return next;
    });
  }

  Future<void> _run(Future<AssistantTurn> Function() call) async {
    if (!mounted) return;
    _retry = () => _run(call);
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final next = await call();
      if (!mounted) return;
      if (next.step == 'fin') return _finish(next.choices.firstOrNull?.id);
      ref.read(analyticsProvider).log('installation_etape', {'etape': next.step});
      setState(() {
        _question = next;
        _selected = next.multiple ? next.preselection.toSet() : {};
      });
    } catch (error) {
      if (mounted) setState(() => _failure = Failure.from(error));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    }
  }

  void _finish(String? choice) => context.goFromHome(switch (choice) {
    'photo' when ref.read(photoEnabledProvider) => '/photo',
    'photo' || 'liste' => '/ingredients',
    _ => '/ma-cuisine',
  });

  Future<void> _sendPhoto() async {
    final repository = ref.read(photoRepositoryProvider);
    try {
      final photo = await repository.pick(camera: true);
      if (photo == null || !mounted) return;
      setState(() => _busy = true);
      final path = await repository.upload(ref.read(currentUidProvider), photo);
      if (mounted) await _answer(AssistantAnswer(photoPath: path), context.t('Photo envoyée', 'Photo sent'));
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showMessage(context, failureText(context, error));
    }
  }

  void _toggle(String id) => setState(() {
    if (id == 'aucun') {
      _selected = {'aucun'};
    } else {
      _selected.remove('aucun');
      if (!_selected.remove(id)) _selected.add(id);
    }
  });

  void _sendText() {
    final text = _text.text.trim();
    if (text.isNotEmpty) _answer(AssistantAnswer(text: text), text);
  }

  @override
  Widget build(BuildContext context) {
    final question = _question;
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            children: [
              for (final line in _history) _Bubble(line.text, mine: line.mine),
              if (_busy)
                const _Bubble('…', mine: false)
              else if (_failure case final failure?)
                _failureView(failure)
              else if (question != null) ...[
                Semantics(liveRegion: true, child: _Bubble(question.message, mine: false)),
                _choices(question),
              ],
            ],
          ),
        ),
        if (question != null && question.allowsText && !_busy && _failure == null)
          // A bar of its own, above the home indicator, like the other bottom actions.
          DecoratedBox(
            decoration: BoxDecoration(
              color: context.palette.card,
              border: Border(top: BorderSide(color: context.palette.line)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _text,
                        maxLength: 200,
                        decoration: InputDecoration(
                          labelText: context.t('Ou écris ta réponse', 'Or type your answer'),
                          counterText: '',
                        ),
                        onSubmitted: (_) => _sendText(),
                      ),
                    ),
                    if (question.allowsPhoto && ref.watch(photoEnabledProvider))
                      IconButton(
                        tooltip: context.t('Prendre l’appareil en photo', 'Take a photo of the appliance'),
                        onPressed: _sendPhoto,
                        icon: const Icon(Icons.photo_camera_outlined),
                      ),
                    IconButton(
                      tooltip: context.t('Envoyer', 'Send'),
                      onPressed: _sendText,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _failureView(Failure failure) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      _Bubble(failure.message, mine: false),
      FilledButton(onPressed: () => _retry(), child: Text(context.t('Réessayer', 'Try again'))),
      OutlinedButton(
        onPressed: () => context.goFromHome('/ma-cuisine'),
        child: Text(context.t('Remplir à la main', 'Fill in by hand')),
      ),
    ],
  );

  Widget _choices(AssistantTurn question) {
    if (!question.multiple) {
      return Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final choice in question.choices)
            ActionChip(
              label: Text(choice.label),
              onPressed: () => _answer(AssistantAnswer(choices: [choice.id]), choice.label),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        if (question.step == 'equipement')
          ApplianceGrid(
            choices: [
              for (final c in question.choices)
                if (!_plainChoices.contains(c.id)) (id: c.id, name: c.label),
            ],
            selected: _selected,
            onToggle: (id, _) => _toggle(id),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final choice in question.choices)
              if (question.step != 'equipement' || _plainChoices.contains(choice.id))
                FilterChip(
                  label: Text(choice.label),
                  selected: _selected.contains(choice.id),
                  onSelected: (_) => _toggle(choice.id),
                ),
          ],
        ),
        FilledButton(
          onPressed: _selected.isEmpty
              ? null
              : () => _answer(
                  AssistantAnswer(choices: _selected.toList()),
                  [
                    for (final c in question.choices)
                      if (_selected.contains(c.id)) c.label,
                  ].join(', '),
                ),
          child: Text(context.t('Continuer', 'Continue')),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.text, {required this.mine});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints: const BoxConstraints(maxWidth: 420),
      decoration: BoxDecoration(
        color: mine ? context.palette.leaf : context.palette.card,
        border: mine ? null : Border.all(color: context.palette.line),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(mine ? 18 : 4),
          bottomRight: Radius.circular(mine ? 4 : 18),
        ),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(color: mine ? context.palette.onLeaf : context.palette.ink),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 8,
        children: [
          if (!mine)
            IconBadge(
              icon: Icons.restaurant,
              background: context.palette.leafSoft,
              foreground: context.palette.leaf,
              size: 30,
            ),
          Flexible(child: bubble),
        ],
      ),
    );
  }
}
