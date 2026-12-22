import 'package:flutter/material.dart';

import '../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../failure.dart';

/// Loading, error and data states, the same on every screen.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.builder, this.onRetry, this.loadingLabel});

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  final String? loadingLabel;

  @override
  Widget build(BuildContext context) => switch (value) {
    AsyncValue(hasValue: true, value: final data) => builder(data as T),
    AsyncValue(:final error?) => ErrorView(error: error, onRetry: onRetry),
    _ => LoadingView(label: loadingLabel),
  };
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(semanticsLabel: context.t('Chargement', 'Loading')),
        if (label != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(label!)),
      ],
    ),
  );
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry, this.other});

  final Object error;
  final VoidCallback? onRetry;
  final Widget? other;

  @override
  Widget build(BuildContext context) => MessageView(
    icon: Icons.cloud_off_outlined,
    message: failureText(context, error),
    actions: [
      if (onRetry != null) FilledButton(onPressed: onRetry, child: Text(context.t('Réessayer', 'Try again'))),
      ?other,
    ],
  );
}

/// Empty states and errors: what happened, and what to do next.
class MessageView extends StatelessWidget {
  const MessageView({super.key, required this.icon, required this.message, this.actions = const []});

  final IconData icon;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 34, color: Theme.of(context).colorScheme.primary),
              ),
            ),
            const SizedBox(height: 20),
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            if (actions.isNotEmpty) const SizedBox(height: 24),
            for (final (index, action) in actions.indexed) ...[if (index > 0) const SizedBox(height: 10), action],
          ],
        ),
      ),
    ),
  );
}

/// Keeps forms and lists readable on wide web windows.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child, this.maxWidth = 640});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    ),
  );
}

void showMessage(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));
