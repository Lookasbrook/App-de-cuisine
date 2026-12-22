import 'package:app_cuisine/core/clock.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// Ma cuisine opens on the room in perspective: one piece of furniture per zone, each a button.
void main() {
  Future<FakeKitchen> openKitchen(WidgetTester tester, {Brightness brightness = Brightness.light}) async {
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final kitchen = FakeKitchen(
      articles: {
        'lait': const PantryItem(zone: Zone.fridge, peremption: '2026-12-20'),
        'beurre': const PantryItem(zone: Zone.fridge, peremption: '2026-12-30'),
        'riz_long': const PantryItem(zone: Zone.pantry),
        'sel': const PantryItem(zone: Zone.spices),
      },
    );
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: kitchen,
        overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 12, 21))],
      ),
    );
    await open(tester, '/ma-cuisine');
    return kitchen;
  }

  testWidgets('chaque zone est un meuble lisible par un lecteur d’écran', (tester) async {
    final semantics = tester.ensureSemantics();
    await openKitchen(tester);
    expect(tester.takeException(), isNull);
    expect(find.semantics.byLabel('Frigo : 2 ingrédients, 1 à utiliser vite'), findsOne);
    expect(find.semantics.byLabel('Congélateur : vide'), findsOne);
    expect(find.semantics.byLabel('Garde-manger : 1 ingrédient'), findsOne);
    expect(find.semantics.byLabel('Épices : 1 ingrédient'), findsOne);
    semantics.dispose();
  });

  testWidgets('toucher le frigo ouvre son contenu', (tester) async {
    final semantics = tester.ensureSemantics();
    final analytics = FakeAnalytics();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        analytics: analytics,
        kitchen: FakeKitchen(
          articles: {'lait': const PantryItem(zone: Zone.fridge, peremption: '2026-12-20')},
        ),
        overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 12, 21))],
      ),
    );
    await open(tester, '/ma-cuisine');
    expect(find.text('Lait'), findsNothing);
    tester.semantics.tap(find.semantics.byLabel(RegExp('^Frigo')));
    await tester.pumpAndSettle();
    expect(find.text('Lait'), findsOneWidget);
    expect(find.textContaining('périmé depuis'), findsOneWidget);
    expect(analytics.events, contains('ma_cuisine_meuble'));
    expect(analytics.parameters['ma_cuisine_meuble'], {'zone': 'frigo'});
    semantics.dispose();
  });

  testWidgets('glisser tourne la pièce, en clair comme en sombre, sans erreur', (tester) async {
    for (final brightness in Brightness.values) {
      await openKitchen(tester, brightness: brightness);
      await tester.timedDrag(
        find.byType(CustomPaint).hitTestable().first,
        const Offset(-160, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('la liste reste à un toucher', (tester) async {
    await openKitchen(tester);
    await tester.tap(find.text('Liste'));
    await tester.pumpAndSettle();
    expect(find.text('Lait'), findsOneWidget);
    expect(find.text('Beurre'), findsOneWidget);
  });
}
