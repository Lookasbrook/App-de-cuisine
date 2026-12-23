import 'package:flutter/material.dart';

import 'brand.dart';

import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/widgets/ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/cook_mode/cooking.dart';
import '../features/usage/screen_time.dart';
import 'l10n/lang.dart';
import 'router.dart';
import 'theme.dart';

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Lives as long as the app.
    ref.watch(screenTimeProvider);
    // A timer rings on any page. Listened to, not watched: the app is not rebuilt at every step.
    ref.listen(cookingProvider, (_, _) {});
    return MaterialApp.router(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Light only, even when the phone is dark: decided with Guy (DESIGN.md, « Pas de mode sombre »).
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
      // System widgets and screen readers speak the chosen language; French until one is chosen (launch market: Québec).
      locale: (ref.watch(languageProvider) ?? Lang.fr).locale,
      supportedLocales: [for (final lang in Lang.values) lang.locale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => LangScope(
        lang: ref.watch(languageProvider) ?? Lang.fr,
        child: ScaledIcons(child: child!),
      ),
    );
  }
}
