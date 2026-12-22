import 'package:app_cuisine/core/clock.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/kitchen/ui/kitchen_scene.dart';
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
    expect(find.semantics.byLabel('Frigo : 2 ingrédients, 1 périmé'), findsOne);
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

  Future<void> openWith(WidgetTester tester, {List<String> appliances = const []}) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: FakeKitchen(
          config: KitchenConfig(equipement: appliances),
          articles: {'lait': const PantryItem(zone: Zone.fridge)},
        ),
      ),
    );
    await open(tester, '/ma-cuisine');
  }

  /// The middle of the fridge on screen: its accessibility rect is in the scene's own coordinates.
  Offset fridgeFront(WidgetTester tester) {
    final semantics = tester.ensureSemantics();
    final local = find.semantics.byLabel(RegExp('^Frigo')).evaluate().single.rect;
    semantics.dispose();
    return tester.getTopLeft(find.byType(KitchenScene)) + local.center;
  }

  testWidgets('toucher un meuble : la porte s’ouvre, puis le contenu s’affiche', (tester) async {
    await openWith(tester);
    await tester.tapAt(fridgeFront(tester));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Lait'), findsNothing, reason: 'la porte est encore en train de s’ouvrir');
    await tester.pumpAndSettle();
    expect(find.text('Lait'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la pièce ne bouge que sous le doigt', (tester) async {
    await openWith(tester);
    Offset fridge() => fridgeFront(tester);
    final atRest = fridge();
    await tester.pump(const Duration(seconds: 2));
    expect(fridge(), atRest, reason: 'rien ne tourne à l’ouverture');

    final finger = await tester.startGesture(tester.getCenter(find.byType(KitchenScene)));
    for (var i = 0; i < 8; i++) {
      await finger.moveBy(const Offset(-15, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final held = fridge();
    expect(held, isNot(atRest));
    await finger.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(fridge(), held, reason: 'la pièce s’arrête avec le doigt');

    await tester.tapAt(held);
    await tester.pumpAndSettle();
    expect(find.text('Lait'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(fridge(), held, reason: 'ouvrir un meuble ne fait pas tourner la pièce');
  });

  testWidgets('moins d’animations demandé : le contenu s’affiche tout de suite', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await openWith(tester);
    await tester.tapAt(fridgeFront(tester));
    await tester.pump();
    await tester.pump();
    expect(find.text('Lait'), findsOneWidget);
  });

  testWidgets('les appareils de la personne sont posés dans la pièce, sans erreur', (tester) async {
    await openWith(
      tester,
      appliances: ['four', 'plaque', 'micro_ondes', 'air_fryer', 'mijoteuse', 'grille_pain', 'mixeur'],
    );
    expect(tester.takeException(), isNull);
    await tester.timedDrag(
      find.byType(CustomPaint).hitTestable().first,
      const Offset(220, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
