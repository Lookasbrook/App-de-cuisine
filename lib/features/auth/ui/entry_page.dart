import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/mark.dart';
import '../../../app/theme.dart';

/// The frame of the two ways in, signing in and creating an account: the logo, a title, the buttons. Nothing behind.
class EntryPage extends StatelessWidget {
  const EntryPage({super.key, required this.title, required this.line, required this.child, this.onBack});

  final String title;
  final String line;
  final Widget child;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: onBack == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: IconButton(
                            tooltip: context.t('Retour', 'Back'),
                            onPressed: onBack,
                            icon: const Icon(Icons.arrow_back),
                          ),
                        ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Align(
                        // A little above the middle, where the eye rests.
                        alignment: const Alignment(0, -0.45),
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(20),
                                    child: const CustomPaint(size: Size.square(76), painter: MarkPainter(tile: true)),
                                  ),
                                ),
                                const SizedBox(height: 22),
                                Semantics(
                                  header: true,
                                  child: Text(title, textAlign: TextAlign.center, style: theme.textTheme.displaySmall),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  line,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted),
                                ),
                                const SizedBox(height: 26),
                                child,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
