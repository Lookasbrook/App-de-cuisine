import 'package:flutter/material.dart';

import '../../app/l10n/lang.dart';
import '../../app/theme.dart';
import '../voice_recorder.dart';

/// « 04:07 »
String formatElapsed(Duration elapsed) =>
    '${elapsed.inMinutes.toString().padLeft(2, '0')}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}';

/// The one button a cook needs: press to speak, press again when done. The words belong to the button.
class BigMicButton extends StatelessWidget {
  const BigMicButton({super.key, required this.recording, required this.onPressed, this.size = 88});

  final bool recording;
  final VoidCallback? onPressed;

  /// Of the round button, never under 56.
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (background, foreground) = onPressed == null
        ? (p.line, p.muted)
        : recording
        ? (p.mango, p.onMango)
        : (p.leaf, p.onLeaf);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(color: background, shape: BoxShape.circle),
                child: Icon(recording ? Icons.stop_rounded : Icons.mic, size: size / 2, color: foreground),
              ),
              Text(
                recording
                    ? context.t('Appuyer quand j’ai fini', 'Press when I’m done')
                    : context.t('Appuyer pour parler', 'Press to speak'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A beating dot and the time recorded so far. Must be mounted ONLY while recording: the dot beats without end.
class RecordingTimer extends StatelessWidget {
  const RecordingTimer({super.key, required this.elapsed});

  final Duration elapsed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: context.t('Enregistrement en cours', 'Recording'),
      value: formatElapsed(elapsed),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          _BeatingDot(color: p.mangoInk),
          Text(
            formatElapsed(elapsed),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: p.mangoInk, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}

/// Still when the phone asks for fewer animations.
class _BeatingDot extends StatefulWidget {
  const _BeatingDot({required this.color});

  final Color color;

  @override
  State<_BeatingDot> createState() => _BeatingDotState();
}

class _BeatingDotState extends State<_BeatingDot> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);
  late final _opacity = Tween<double>(begin: 0.3, end: 1).animate(_controller);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    child: DecoratedBox(
      decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      child: const SizedBox.square(dimension: 14),
    ),
  );
}

/// What to tell the person when the recording ended by itself.
class RecordingNoticeText extends StatelessWidget {
  const RecordingNoticeText(this.notice, {super.key});

  final RecordingNotice notice;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(switch (notice) {
      RecordingNotice.full => context.t(
        'Le texte est plein : tes derniers mots peuvent manquer. Envoie cette partie, puis continue.',
        'The text is full: your last words may be missing. Send this part, then go on.',
      ),
      RecordingNotice.interrupted => context.t(
        'L’enregistrement s’est arrêté. Ton texte est gardé : tu peux reprendre à la suite.',
        'The recording stopped. Your text is kept: you can carry on from there.',
      ),
    }, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.mangoInk)),
  );
}
