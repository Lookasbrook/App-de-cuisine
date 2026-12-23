import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/ui.dart';
import '../../../core/firebase/feature_flags.dart';
import '../../../core/voice.dart';
import '../../../core/widgets/living_photo.dart';
import '../../../core/widgets/chat.dart';
import '../../capture/data/photo_repository.dart';
import '../data/ribo_repository.dart';
import '../domain/ribo_message.dart';
import '../ribo_chat.dart';
import '../../suggestions/ui/today_dishes.dart';
import 'ribo_cards.dart';

/// Finding what to cook: from a photo, a list, a country, or a sentence. Not a character one chats with: a search
/// whose answers are dishes and things to confirm.
class RiboScreen extends ConsumerStatefulWidget {
  const RiboScreen({super.key});

  @override
  ConsumerState<RiboScreen> createState() => _RiboScreenState();
}

class _RiboScreenState extends ConsumerState<RiboScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  late final Dictation _dictation;
  bool _listening = false;
  String? _micError;

  @override
  void initState() {
    super.initState();
    _dictation = ref.read(dictationProvider);
    unawaited(ref.read(riboRepositoryProvider).wake());
  }

  @override
  void dispose() {
    _dictation.stop();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) return _scroll.jumpTo(_scroll.position.maxScrollExtent);
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  });

  void _send([String? preset]) {
    final text = (preset ?? _text.text).trim();
    if (text.isEmpty || ref.read(riboChatProvider).busy) return;
    if (_listening) unawaited(_dictation.stop());
    setState(() {
      _listening = false;
      _micError = null;
    });
    _text.clear();
    unawaited(ref.read(riboChatProvider.notifier).send(text, context.lang));
  }

  Future<void> _photo() async {
    unawaited(ref.read(photoRepositoryProvider).wake());
    final lang = context.lang;
    final camera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(context.t('Prendre une photo', 'Take a photo')),
              onTap: () => Navigator.pop(context, true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(context.t('Choisir une photo', 'Choose a photo')),
              onTap: () => Navigator.pop(context, false),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (camera == null || !mounted) return;
    await ref.read(riboChatProvider.notifier).photo(camera: camera, lang: lang);
  }

  Future<void> _listen() async {
    if (_listening) {
      await _dictation.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _listening = true;
      _micError = null;
    });
    final started = await _dictation.start(
      lang: context.lang,
      onWords: (words, done) {
        if (!mounted) return;
        setState(() {
          _text.text = words;
          if (done) _listening = false;
        });
        if (done && words.trim().isNotEmpty) _send();
      },
    );
    if (!started && mounted) {
      setState(() {
        _listening = false;
        _micError = context.t(
          'Le micro n’est pas disponible. Autorise-le dans les réglages, ou écris.',
          'The microphone isn’t available. Allow it in Settings, or type.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(riboChatProvider);
    ref.listen(riboChatProvider, (_, _) => _toBottom());
    final p = context.palette;
    final last = chat.messages.lastOrNull?.reply;
    final error = _micError ?? chat.failure?.messageIn(context.lang);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Text(context.t('Cuisiner', 'Cook')),
        actions: [
          if (chat.messages.isNotEmpty)
            IconButton(
              tooltip: context.t('Nouvelle recherche', 'New search'),
              onPressed: chat.busy ? null : ref.read(riboChatProvider.notifier).clear,
              icon: const Icon(Icons.restart_alt),
            ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            children: [
              Expanded(
                child: chat.messages.isEmpty && error == null
                    ? _Welcome(onAsk: _send, photo: ref.watch(photoEnabledProvider))
                    : ListView(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        children: [
                          for (final (index, message) in chat.messages.indexed)
                            _Message(key: ValueKey(index), message: message),
                          if (chat.busy)
                            _Searching(
                              chat.looking
                                  ? context.t('Analyse de la photo…', 'Analysing the photo…')
                                  : context.t('Recherche en cours…', 'Searching…'),
                            ),
                          if (error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Row(
                                spacing: 10,
                                children: [
                                  Icon(Icons.error_outline, color: p.chili),
                                  Expanded(
                                    child: Text(error, style: TextStyle(color: p.chili)),
                                  ),
                                  if (chat.retry case final retry? when _micError == null)
                                    TextButton(
                                      onPressed: () => _send(retry),
                                      child: Text(context.t('Réessayer', 'Try again')),
                                    ),
                                ],
                              ),
                            ),
                          if (chat.messages.any((m) => m.reply?.demo ?? false)) const _DemoNote(),
                          if (!chat.busy && last != null && last.suggestions.isNotEmpty)
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final s in last.suggestions)
                                  ActionChip(label: Text(s), onPressed: () => _send(s), side: BorderSide.none),
                              ],
                            ),
                        ],
                      ),
              ),
              ChatComposer(
                controller: _text,
                enabled: !chat.busy,
                maxLength: 500,
                useSafeArea: false,
                hintText: _listening
                    ? context.t('À toi de parler…', 'Go ahead, speak…')
                    : context.t('Ingrédient, envie…', 'Food, craving…'),
                sendTooltip: context.t('Chercher', 'Search'),
                onSend: _send,
                // On the first view the photo is already the first choice of the page.
                leading: ref.watch(photoEnabledProvider) && chat.messages.isNotEmpty
                    ? IconButton(
                        tooltip: context.t('Envoyer une photo', 'Send a photo'),
                        onPressed: chat.busy ? null : _photo,
                        style: IconButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: p.leaf),
                        icon: const Icon(Icons.photo_camera_outlined),
                      )
                    : null,
                trailingExtra: IconButton(
                  tooltip: _listening
                      ? context.t('Arrêter la dictée', 'Stop dictation')
                      : context.t('Dicter', 'Dictate'),
                  isSelected: _listening,
                  onPressed: chat.busy ? null : _listen,
                  style: IconButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: p.leaf),
                  icon: Icon(_listening ? Icons.stop_circle_outlined : Icons.mic_none),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.message});

  final RiboMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.reply == null;
    final photo = message.photo;
    final theme = Theme.of(context);
    final said = photo != null
        ? Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.memory(
                  Uint8List.fromList(photo),
                  width: 160,
                  height: 160,
                  fit: BoxFit.cover,
                  cacheWidth: 480,
                  semanticLabel: context.t('Ta photo', 'Your photo'),
                  errorBuilder: (_, _, _) => const SizedBox.square(dimension: 80, child: Icon(Icons.image_outlined)),
                ),
              ),
            ),
          )
        : Padding(
            padding: EdgeInsets.only(top: mine ? 16 : 0, bottom: mine ? 6 : 14),
            child: Text(
              message.text,
              style: mine
                  ? theme.textTheme.headlineSmall
                  : theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted, height: 1.4),
            ),
          );
    final reply = message.reply;
    if (reply == null) return said;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(index: 0, child: said),
        if (reply.notice.isNotEmpty) _Notice(reply.notice),
        if (reply.dishes.isNotEmpty) Entrance(index: 2, child: RiboDishes(dishes: reply.dishes)),
        for (final (index, action) in reply.actions.indexed)
          Entrance(
            // By what it proposes, not by its place: a card before it may go away too.
            key: ValueKey(
              '${action.kind.id}:${action.value}:'
              '${reply.actions.take(index).where((a) => a.kind == action.kind && a.value == action.value).length}',
            ),
            index: 3 + index,
            child: RiboActionCard(action: action),
          ),
      ],
    );
  }
}

/// Something left out for the person's safety.
class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(color: context.palette.leafSoft, borderRadius: BorderRadius.circular(12)),
    child: Row(
      spacing: 10,
      children: [
        Icon(Icons.shield_outlined, size: context.iconSize(20), color: context.palette.leafDeep),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.leafDeep)),
        ),
      ],
    ),
  );
}

class _DemoNote extends StatelessWidget {
  const _DemoNote();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(color: context.palette.mango, shape: BoxShape.circle),
            ),
          ),
          TextSpan(
            text: context.t(
              'Mode démonstration\u00A0: l’IA n’est pas encore branchée, la recherche suit des règles simples.',
              'Demo mode: the AI isn’t connected yet, search follows simple rules.',
            ),
          ),
        ],
      ),
      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.palette.muted),
    ),
  );
}

class _Searching extends StatelessWidget {
  const _Searching(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted)),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            minHeight: 5,
            color: context.palette.leaf,
            backgroundColor: context.palette.line,
          ),
        ),
      ],
    ),
  );
}

/// Before the first search: the three ways in, then examples of what can be asked in a sentence.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.onAsk, required this.photo});

  final ValueChanged<String> onAsk;
  final bool photo;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final ways = [
      if (photo)
        (
          Icons.photo_camera_outlined,
          context.t('Photographier mon frigo', 'Photograph my fridge'),
          context.t('L’IA reconnaît tes ingrédients, tu confirmes.', 'The AI spots your ingredients, you confirm.'),
          () => context.push('/photo'),
        ),
      (
        Icons.checklist,
        context.t('Cocher mes ingrédients', 'Tick my ingredients'),
        context.t('Puis tu choisis un pays et tu vois les plats.', 'Then pick a country and see the dishes.'),
        () => context.push('/ingredients?suite=cuisines'),
      ),
      (
        Icons.public,
        context.t('Partir d’un pays', 'Start from a country'),
        context.t('Sénégal, Québec, Vietnam, Italie…', 'Senegal, Québec, Vietnam, Italy…'),
        () => context.go('/explorer'),
      ),
    ];
    final ideas = [
      context.t('Un plat rapide', 'Something quick'),
      context.t('J’ai du poulet et du riz', 'I have chicken and rice'),
      context.t('Riche en protéines', 'High in protein'),
      context.t('Sans porc', 'No pork'),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        Text(context.t('Qu’est-ce qu’on cuisine ?', 'What are we cooking?'), style: theme.textTheme.headlineMedium),
        const SizedBox(height: 16),
        for (final (index, (icon, title, line, open)) in ways.indexed)
          Entrance(
            index: index + 1,
            child: Column(
              children: [
                if (index > 0) const Divider(indent: 42),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  leading: Icon(icon, color: p.leaf, size: context.iconSize(26)),
                  title: Text(title, style: theme.textTheme.titleMedium),
                  subtitle: Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
                  trailing: Icon(Icons.chevron_right, color: p.muted),
                  onTap: open,
                ),
              ],
            ),
          ),
        SectionTitle(context.t('Ou écris ce que tu cherches', 'Or type what you’re after')),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final idea in ideas)
              ActionChip(label: Text(idea), onPressed: () => onAsk(idea), side: BorderSide.none),
          ],
        ),
        SectionTitle(context.t('Des idées pour ce soir', 'Ideas for tonight')),
        const TodayDishes(),
      ],
    );
  }
}

/// Where « ouvrir » leads. Null for a screen this version does not have.
String? riboRoute(String value) => switch (value) {
  'photo' => '/photo',
  'cuisine' => '/ma-cuisine',
  'courses' => '/courses',
  'explorer' => '/explorer',
  'profil' => '/profil',
  _ when RegExp(r'^pays:[A-Za-z0-9_-]+$').hasMatch(value) => '/cuisine/${value.substring(5)}',
  _ when RegExp(r'^cuisiner:[A-Za-z0-9_-]+$').hasMatch(value) =>
    // Through the recipe card, never straight to the steps: that is where the allergy warning and the servings are.
    '/recette/${value.substring(9)}',
  _ => null,
};

void openRibo(BuildContext context, String value) {
  final route = riboRoute(value);
  if (route == null) return;
  const {'/ma-cuisine', '/courses', '/explorer'}.contains(route) ? context.go(route) : context.push(route);
}
