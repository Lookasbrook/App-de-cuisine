import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/app_config.dart';
import '../../../core/firebase/crash_reporter.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('app-cuisine')),
    body: Center(
      child: ref.watch(appConfigProvider).env == AppEnv.prod
          ? null
          : TextButton(
              onPressed: ref.read(crashReporterProvider).testCrash,
              child: const Text('Plantage de test'),
            ),
    ),
  );
}
