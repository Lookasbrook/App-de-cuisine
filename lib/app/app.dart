import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/widgets/ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import 'theme.dart';

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'app-cuisine',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    // Follows the phone's appearance setting (HIG: support both, no in-app switch).
    darkTheme: buildTheme(Brightness.dark),
    themeMode: ThemeMode.system,
    routerConfig: ref.watch(routerProvider),
    // Launch market is Québec: system widgets speak French (screen readers said "Back", "Dismiss").
    locale: const Locale('fr', 'CA'),
    supportedLocales: const [Locale('fr', 'CA'), Locale('fr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => ScaledIcons(child: child!),
  );
}
