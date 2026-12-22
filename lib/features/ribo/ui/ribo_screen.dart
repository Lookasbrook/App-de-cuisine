import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/brand.dart';
import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/ui.dart';
import '../../../core/firebase/feature_flags.dart';
import '../../../core/voice.dart';
import '../../../core/widgets/chat.dart';
import '../../../core/widgets/living_photo.dart';
import '../../capture/data/photo_repository.dart';
import '../data/ribo_repository.dart';
import '../domain/ribo_message.dart';
import '../ribo_chat.dart';
import 'ribo_cards.dart';

/// Talk with Ribo: what to cook, with what, and let it prepare things in the app.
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
    if (!_scroll.hasClients) return;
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
        titleSpacing: 20,
        title: const BrandMark(size: 32),
        actions: [
          if (chat.messages.isNotEmpty)
            IconButton(
              tooltip: context.t('Nouvelle discussion', 'New chat'),
              onPressed: chat.busy ? null : ref.read(riboChatProvider.notifier).clear,
              icon: const Icon(Icons.edit_note_rounded),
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
                    ? _Welcome(onAsk: _send)
                    : ListView(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        children: [
                          if (chat.messages.any((m) => m.reply?.demo ?? false)) const _DemoNote(),
                          for (final (index, message) in chat.messages.indexed)
                            _Message(key: ValueKey(index), message: message),
                          if (chat.busy)
                            ThinkingIndicator(
                              avatarIcon: Icons.ramen_dining,
                              label: chat.looking ? context.t('Je regarde ta photo…', 'Looking at your photo…') : null,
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
                          if (!chat.busy && last != null && last.suggestions.isNotEmpty)
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final s in last.suggestions)
                                  ActionChip(
                                    label: Text(s),
                                    onPressed: () => _send(s),
                                    side: BorderSide(color: p.leaf),
                                    backgroundColor: p.card,
                                    labelStyle: TextStyle(color: p.leafDeep, fontWeight: FontWeight.w600),
                                  ),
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
                    ? context.t('Je t’écoute…', 'I’m listening…')
                    : context.t('Dis-moi ce que tu as…', 'Tell me what you have…'),
                sendTooltip: context.t('Envoyer', 'Send'),
                onSend: _send,
                leading: ref.watch(photoEnabledProvider)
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
                      : context.t('Parler à Ribo', 'Talk to Ribo'),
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
    final bubble = ChatBubble(
      mine: mine,
      avatarIcon: Icons.ramen_dining,
      child: photo != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                Uint8List.fromList(photo),
                width: 220,
                height: 220,
                fit: BoxFit.cover,
                cacheWidth: 660,
                semanticLabel: context.t('Ta photo', 'Your photo'),
                errorBuilder: (_, _, _) => const SizedBox.square(dimension: 80, child: Icon(Icons.image_outlined)),
              ),
            )
          : Text(
              message.text,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: mine ? context.palette.onLeaf : null, height: 1.4),
            ),
    );
    final reply = message.reply;
    if (reply == null) return bubble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(index: 0, child: bubble),
        if (reply.notice.isNotEmpty) _Notice(reply.notice),
        if (reply.dishes.isNotEmpty) Entrance(index: 2, child: RiboDishes(dishes: reply.dishes)),
        for (final (index, action) in reply.actions.indexed)
          Entrance(
            index: 3 + index,
            child: RiboActionCard(action: action),
          ),
      ],
    );
  }
}

/// Something Ribo left out for the person's safety.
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
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(color: context.palette.mangoSoft, borderRadius: BorderRadius.circular(12)),
    child: Text(
      context.t(
        'Mode démonstration : Ribo suit des règles simples en attendant sa vraie intelligence.',
        'Demo mode: Ribo follows simple rules until its real intelligence is switched on.',
      ),
      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.palette.mangoInk),
    ),
  );
}

/// Before the first message: what Ribo can do, as things to tap rather than to read.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.onAsk});

  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final ideas = [
      (Icons.kitchen_outlined, context.t('Que cuisiner avec ce que j’ai ?', 'What can I cook with what I have?')),
      (Icons.bolt_outlined, context.t('Un plat rapide, moins de 30 minutes', 'Something quick, under 30 minutes')),
      (Icons.fitness_center, context.t('Je veux prendre de la masse', 'I want to build muscle')),
      (Icons.block, context.t('Je n’aime pas les champignons', 'I don’t like mushrooms')),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        const LivingPhoto(photo: 'assets/photos/thieboudienne.jpg', steam: true, aspectRatio: 16 / 9, radius: 24),
        const SizedBox(height: 20),
        Text(context.t('On cuisine quoi ?', 'What are we cooking?'), style: theme.textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text(
          context.t(
            'Écris, parle ou envoie une photo. Je trouve le plat, je remplis tes courses et ta cuisine. Tu confirmes toujours.',
            'Type, talk or send a photo. I find the dish and fill your shopping list and kitchen. You always confirm.',
          ),
          style: theme.textTheme.bodyLarge?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 16),
        for (final (index, (icon, text)) in ideas.indexed)
          Entrance(
            index: index + 1,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: p.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: p.line),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Icon(icon, color: p.leaf),
                  title: Text(text, style: theme.textTheme.titleSmall),
                  trailing: Icon(Icons.north_east, size: 18, color: p.muted),
                  onTap: () => onAsk(text),
                ),
              ),
            ),
          ),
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
  _ => null,
};

void openRibo(BuildContext context, String value) {
  final route = riboRoute(value);
  if (route == null) return;
  const {'/ma-cuisine', '/courses', '/explorer'}.contains(route) ? context.go(route) : context.push(route);
}
