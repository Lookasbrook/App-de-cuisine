import 'package:flutter/material.dart';

import '../../app/l10n/lang.dart';
import '../../app/theme.dart';

/// The frame of a question: its title, the answers, and one button under the thumb.
class QuestionPage extends StatelessWidget {
  const QuestionPage({
    super.key,
    required this.title,
    required this.child,
    this.line,
    this.action,
    this.onDone,
    this.busy = false,
  });

  final String title;
  final String? line;
  final Widget child;
  final String? action;
  final VoidCallback? onDone;

  /// Shows a wheel in the button, which waits.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                children: [
                  Semantics(header: true, child: Text(title, style: theme.textTheme.displaySmall)),
                  if (line case final line?)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(line, style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted)),
                    ),
                  const SizedBox(height: 22),
                  child,
                ],
              ),
            ),
          ),
        ),
        if (action case final action?)
          SafeArea(
            top: false,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: busy ? null : onDone,
                      child: busy
                          ? SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: context.palette.leaf),
                            )
                          : Text(action, textAlign: TextAlign.center),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// How far the person is.
class StepBar extends StatelessWidget {
  const StepBar({super.key, required this.step, required this.total});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: context.t('Étape ${step + 1} sur $total', 'Step ${step + 1} of $total'),
      child: TweenAnimationBuilder(
        tween: Tween(end: (step + 1) / total),
        duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 520),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: value, minHeight: 5, color: p.leaf, backgroundColor: p.line),
        ),
      ),
    );
  }
}
