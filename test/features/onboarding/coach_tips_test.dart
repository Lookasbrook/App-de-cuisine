import 'package:app_cuisine/app/l10n/lang.dart';
import 'package:app_cuisine/app/theme.dart';
import 'package:app_cuisine/core/widgets/coach_tip.dart';
import 'package:app_cuisine/features/onboarding/data/tips_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../helpers/fakes.dart';

/// Each main screen explains itself once, without ever standing in the way.
void main() {
  /// The app as opened on a phone whose tips are kept in [store]: pumping it again is a new launch.
  Future<void> launch(
    WidgetTester tester,
    MemoryTipsStore store, {
    Lang lang = Lang.fr,
    FakeAnalytics? analytics,
  }) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        analytics: analytics,
        lang: lang,
        tips: store,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tip(Tip tip, [Lang lang = Lang.fr]) => find.text(tip.textIn(lang));

  const places = {Tip.home: '/', Tip.kitchen: '/ma-cuisine', Tip.ribo: '/ribo', Tip.recipe: '/recette/yassa-poulet'};

  for (final lang in Lang.values) {
    testWidgets('première visite, en ${lang.name} : un conseil par écran, le sien', (tester) async {
      await launch(tester, MemoryTipsStore(), lang: lang);
      for (final MapEntry(key: expected, value: place) in places.entries) {
        await open(tester, place);
        if (expected == Tip.recipe) {
          await tester.scrollUntilVisible(find.byType(CoachTip), 200, scrollable: find.byType(Scrollable).first);
        }
        expect(find.byType(CoachTip), findsOneWidget, reason: place);
        expect(tip(expected, lang), findsOneWidget, reason: place);
        expect(find.text(lang.t('Compris', 'Got it')), findsOneWidget, reason: place);
      }
    });
  }

  testWidgets('le conseil ne bloque rien : l’écran reste utilisable sans le fermer', (tester) async {
    await launch(tester, MemoryTipsStore());
    await tapText(tester, 'Trouver un plat');
    expect(tip(Tip.home), findsNothing, reason: 'on a changé d’écran');
  });

  testWidgets('« Compris » ferme le conseil, qui ne revient pas au lancement suivant', (tester) async {
    final (store, analytics) = (MemoryTipsStore(), FakeAnalytics());
    await launch(tester, store, analytics: analytics);
    await tapText(tester, 'Compris');
    expect(tip(Tip.home), findsNothing);
    expect(store.seen, {Tip.home});
    expect(analytics.parameters['conseil_ferme'], {'conseil': 'accueil', 'par': 'compris'});

    await launch(tester, store);
    expect(tip(Tip.home), findsNothing);
    await open(tester, '/ma-cuisine');
    expect(tip(Tip.kitchen), findsOneWidget, reason: 'les autres écrans gardent le leur');
  });

  testWidgets('la croix ferme aussi', (tester) async {
    final store = MemoryTipsStore();
    await launch(tester, store);
    await tester.tap(find.byTooltip('Fermer le conseil'));
    await tester.pumpAndSettle();
    expect(tip(Tip.home), findsNothing);
    expect(store.seen, {Tip.home});
  });

  testWidgets('le profil réaffiche les conseils', (tester) async {
    final (store, analytics) = (MemoryTipsStore({...Tip.values}), FakeAnalytics());
    await launch(tester, store, analytics: analytics);
    expect(tip(Tip.home), findsNothing);
    await open(tester, '/profil');
    await tester.scrollUntilVisible(
      find.text('Réafficher les conseils d’utilisation'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Réafficher les conseils d’utilisation');
    expect(find.textContaining('les conseils reviennent'), findsOneWidget);
    expect(store.seen, isEmpty);
    expect(analytics.events, contains('conseils_reaffiches'));
    await open(tester, '/');
    expect(tip(Tip.home), findsOneWidget);
  });

  testWidgets('petit écran, texte à 200 % : les conseils tiennent', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    for (final tip in Tip.values) {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(tip),
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(body: ListView(children: [CoachTip(tip)])),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: tip.id);
      expect(find.text(tip.textIn(Lang.fr)), findsOneWidget);
    }
  });

  test('les conseils fermés sont retrouvés au lancement suivant, sur l’appareil', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final first = await DeviceTipsStore.open();
    expect(first.load(), isEmpty);
    await first.save({Tip.home, Tip.recipe});
    expect((await DeviceTipsStore.open()).load(), {Tip.home, Tip.recipe});

    await first.save(const {});
    expect((await DeviceTipsStore.open()).load(), isEmpty);
  });
}
