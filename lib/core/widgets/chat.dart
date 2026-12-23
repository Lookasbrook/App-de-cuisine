import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'ui.dart';

/// Chat message bubble shared by the kitchen setup assistant and the cook-mode AI assistant.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.child,
    required this.mine,
    this.avatarIcon = Icons.auto_awesome,
    this.footer,
  });

  final Widget child;
  final bool mine;
  final IconData avatarIcon;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
      constraints: const BoxConstraints(maxWidth: 440),
      decoration: BoxDecoration(
        color: mine ? p.leaf : p.card,
        border: mine ? null : Border.all(color: p.line),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: Radius.circular(mine ? 20 : 6),
          bottomRight: Radius.circular(mine ? 6 : 20),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [child, ?footer],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 8,
        children: [
          if (!mine) LeadIcon(icon: avatarIcon, color: p.leaf),
          Flexible(child: bubble),
        ],
      ),
    );
  }
}

/// Animated three-dot thinking indicator, in a bubble.
/// Must be mounted ONLY while busy so repeating animations never block `pumpAndSettle`.
class ThinkingIndicator extends StatelessWidget {
  const ThinkingIndicator({super.key, this.label, this.avatarIcon = Icons.auto_awesome});

  final String? label;
  final IconData avatarIcon;

  @override
  Widget build(BuildContext context) => ChatBubble(
    mine: false,
    avatarIcon: avatarIcon,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        ThinkingDots(color: context.palette.leaf),
        if (label case final label?)
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
            ),
          ),
      ],
    ),
  );
}

/// Three dots rising in turn; still when the phone asks for fewer animations.
/// Must be mounted ONLY while busy, like [ThinkingIndicator].
class ThinkingDots extends StatefulWidget {
  const ThinkingDots({super.key, required this.color});

  final Color color;

  @override
  State<ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<ThinkingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        for (var i = 0; i < 3; i++)
          if (reduced)
            _dot(widget.color.withValues(alpha: 0.65))
          else
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final phase = (_controller.value * 2 * math.pi) - (i * 0.9);
                final wave = (math.sin(phase) + 1) / 2;
                return Transform.translate(
                  offset: Offset(0, -3 * wave),
                  child: _dot(widget.color.withValues(alpha: 0.35 + 0.65 * wave)),
                );
              },
            ),
      ],
    );
  }

  Widget _dot(Color color) => DecoratedBox(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: const SizedBox(width: 7, height: 7),
  );
}

/// ChatGPT-style pill composer bar pinned at the bottom of a chat view.
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onSend,
    required this.sendTooltip,
    this.enabled = true,
    this.readOnly = false,
    this.maxLength = 300,
    this.onChanged,
    this.leading,
    this.trailingExtra,
    this.useSafeArea = true,
  });

  final TextEditingController controller;
  final String hintText;
  final VoidCallback onSend;
  final String sendTooltip;
  final bool enabled;

  /// While the voice writes: typed words would be overwritten. Sending stays possible.
  final bool readOnly;
  final int maxLength;
  final ValueChanged<String>? onChanged;
  final Widget? leading;
  final Widget? trailingExtra;
  final bool useSafeArea;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.ground,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: p.line, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 4,
            children: [
              ?leading,
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  readOnly: readOnly,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: maxLength,
                  // Not a sign-in field: keep the password manager out of the conversation.
                  autofillHints: null,
                  textInputAction: TextInputAction.send,
                  onChanged: onChanged,
                  onSubmitted: (_) => onSend(),
                  decoration: InputDecoration(
                    hintText: hintText,
                    counterText: '',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  ),
                ),
              ),
              ?trailingExtra,
              // Nothing written: nothing to send, and it shows.
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (_, value, _) => IconButton.filled(
                  tooltip: sendTooltip,
                  onPressed: enabled && value.text.trim().isNotEmpty ? onSend : null,
                  style: IconButton.styleFrom(
                    backgroundColor: p.leaf,
                    foregroundColor: p.onLeaf,
                    disabledBackgroundColor: p.line,
                    minimumSize: const Size(44, 44),
                  ),
                  icon: const Icon(Icons.arrow_upward, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.card,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: useSafeArea ? SafeArea(top: false, child: content) : content,
    );
  }
}
