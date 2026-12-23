import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/chat.dart';

/// The wait for an answer: three moving dots and a short line that moves on, then stays on the last one.
/// Must be mounted only while busy: the dots repeat for as long as it is on screen.
class RiboThinking extends StatefulWidget {
  const RiboThinking({super.key, this.photo = false});

  /// Waiting for a photo to be read rather than for words.
  final bool photo;

  /// How long each line stays.
  static const step = Duration(milliseconds: 1600);

  @override
  State<RiboThinking> createState() => _RiboThinkingState();
}

class _RiboThinkingState extends State<RiboThinking> {
  static const _lines = 3;

  int _line = 0;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(RiboThinking.step, (timer) {
      setState(() => _line++);
      if (_line == _lines - 1) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = switch ((widget.photo, _line)) {
      (true, 0) => context.t('Ribo regarde ta photo…', 'Ribo is looking at your photo…'),
      (true, 1) => context.t('Je reconnais les ingrédients…', 'Spotting the ingredients…'),
      (true, _) => context.t('Je prépare la liste à confirmer…', 'Getting the list ready for you to confirm…'),
      (false, 0) => context.t('Ribo regarde ta cuisine…', 'Ribo is looking at your kitchen…'),
      (false, 1) => context.t('Je vérifie tes ingrédients…', 'Checking your ingredients…'),
      (false, _) => context.t('Je prépare tes idées…', 'Getting your ideas ready…'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        spacing: 12,
        children: [
          ThinkingDots(color: p.mango),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
                layoutBuilder: (current, previous) =>
                    Stack(alignment: AlignmentDirectional.centerStart, children: [...previous, ?current]),
                child: Text(
                  label,
                  key: ValueKey(_line),
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: p.muted),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
