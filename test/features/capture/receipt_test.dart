import 'package:app_cuisine/app/l10n/lang.dart';
import 'package:app_cuisine/core/clock.dart';
import 'package:app_cuisine/core/firebase/feature_flags.dart';
import 'package:app_cuisine/features/capture/data/photo_repository.dart';
import 'package:app_cuisine/features/ingredients/domain/detection.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/lists/domain/shopping_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const _toggle = 'Retirer aussi de ma liste de courses';

void main() {
  late FakePhotos photos;
  late FakeKitchen kitchen;
  late FakeLists lists;
  late FakeAnalytics analytics;

  Future<void> start(
    WidgetTester tester, {
    String at = '/photo?mode=facture',
    Detection detection = const Detection(ingredientIds: ['tomate', 'lait']),
    bool cancel = false,
    Map<String, PantryItem> stocked = const {},
    Map<String, ShoppingItem> shopping = const {},
    Lang lang = Lang.fr,
    bool photoEnabled = true,
  }) async {
    photos = FakePhotos()
      ..detection = detection
      ..cancel = cancel;
    kitchen = FakeKitchen(articles: stocked);
    lists = FakeLists(shopping: shopping);
    analytics = FakeAnalytics();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: kitchen,
        lists: lists,
        analytics: analytics,
        lang: lang,
        overrides: [
          photoRepositoryProvider.overrideWithValue(photos),
          photoEnabledProvider.overrideWithValue(photoEnabled),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 23, 12)),
        ],
      ),
    );
    await open(tester, at);
  }

  testWidgets('la facture précoche avec la zone ; rien n’est rangé avant la confirmation', (tester) async {
    await start(tester);
    expect(photos.picked, [PhotoScanMode.receipt]);
    expect(photos.read, [PhotoScanMode.receipt]);
    expect(find.text('Lu sur la facture · Frigo'), findsOneWidget);
    expect(find.text('Lu sur la facture · Garde-manger'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'Lait')).value, isTrue);
    expect(kitchen.writes, 0);
    expect(find.text(_toggle), findsNothing, reason: 'rien de tout ça n’est sur la liste');

    await tester.tap(find.widgetWithText(CheckboxListTile, 'Tomate'));
    await tester.pump();
    await tapText(tester, 'Ajouter 1');
    expect(kitchen.articles.keys, {'lait'});
    expect(kitchen.articles['lait']!.zone, Zone.fridge);
    expect(find.text('Ma cuisine'), findsWidgets, reason: 'on range ses courses : on arrive dans la cuisine');
    expect(analytics.events, containsAllInOrder(['photo_prise', 'facture_analysee', 'facture_confirmee']));
    expect(analytics.events, isNot(contains('photo_analysee')));
    expect(analytics.parameters['facture_confirmee'], {'nb': 1, 'ajoutes': 1, 'corriges': 1, 'courses': 0});
  });

  testWidgets('ce qui est acheté quitte la liste de courses, le reste y reste', (tester) async {
    await start(
      tester,
      shopping: const {'lait': ShoppingItem(), 'tomate': ShoppingItem(done: true), 'riz_long': ShoppingItem()},
    );
    final toggle = find.widgetWithText(SwitchListTile, _toggle);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue, reason: 'coché d’avance');
    // Not bought after all: it stays on the list too.
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Tomate'));
    await tester.pump();
    expect(lists.shopping, hasLength(3), reason: 'rien avant la confirmation');
    await tapText(tester, 'Ajouter 1');
    expect(kitchen.articles.keys, {'lait'});
    expect(lists.shopping.keys, {'tomate', 'riz_long'});
    expect(analytics.parameters['facture_confirmee']!['courses'], 1);
  });

  testWidgets('interrupteur coupé : la liste de courses ne bouge pas', (tester) async {
    await start(tester, shopping: const {'lait': ShoppingItem()});
    await tapText(tester, _toggle);
    await tapText(tester, 'Ajouter 2');
    expect(kitchen.articles.keys.toSet(), {'tomate', 'lait'});
    expect(lists.shopping.keys, {'lait'});
  });

  testWidgets('un aliment déjà là mais seulement deviné ne quitte pas la liste', (tester) async {
    await start(
      tester,
      detection: const Detection(ingredientIds: ['tomate'], unsure: ['lait']),
      stocked: const {'lait': PantryItem(zone: Zone.fridge)},
      shopping: const {'lait': ShoppingItem()},
    );
    expect(find.text(_toggle), findsNothing);
    await tapText(tester, 'Ajouter 1');
    expect(lists.shopping.keys, {'lait'});
  });

  testWidgets('tout est déjà dans la cuisine : le bouton dit qu’il met la liste à jour', (tester) async {
    await start(
      tester,
      detection: const Detection(ingredientIds: ['lait']),
      stocked: const {'lait': PantryItem(zone: Zone.fridge, quantite: '2 L')},
      shopping: const {'lait': ShoppingItem()},
    );
    expect(find.text('Lu sur la facture · Frigo · déjà dans ta cuisine'), findsOneWidget);
    await tapText(tester, 'Mettre ma liste à jour');
    expect(kitchen.writes, 0);
    expect(kitchen.articles['lait']!.quantite, '2 L');
    expect(lists.shopping, isEmpty);
  });

  testWidgets('décocher une ligne mal lue ne retire pas ce qu’on a déjà à la maison', (tester) async {
    await start(
      tester,
      stocked: const {'lait': PantryItem(zone: Zone.fridge, quantite: '2 L')},
      shopping: const {'lait': ShoppingItem()},
    );
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Lait'));
    await tester.pump();
    expect(find.text(_toggle), findsNothing);
    await tapText(tester, 'Ajouter 1');
    expect(kitchen.articles.keys.toSet(), {'lait', 'tomate'});
    expect(kitchen.articles['lait']!.quantite, '2 L');
    expect(lists.shopping.keys, {'lait'}, reason: 'pas acheté : il reste à acheter');
  });

  testWidgets('racheté alors que l’ancien est périmé : le nouveau le remplace, à la même place', (tester) async {
    await start(
      tester,
      detection: const Detection(ingredientIds: ['lait']),
      stocked: const {'lait': PantryItem(zone: Zone.freezer, peremption: '2026-12-01')},
    );
    await tapText(tester, 'Ajouter 1');
    expect(kitchen.articles['lait']!.peremption, isNull);
    expect(kitchen.articles['lait']!.zone, Zone.freezer);
  });

  testWidgets('la suite d’une longue facture est lue comme une facture', (tester) async {
    await start(tester);
    photos.detection = const Detection(ingredientIds: ['oignon']);
    await tapText(tester, 'Ajouter une autre photo');
    expect(photos.read, [PhotoScanMode.receipt, PhotoScanMode.receipt]);
    await tapText(tester, 'Ajouter 3');
    expect(kitchen.articles.keys.toSet(), {'tomate', 'lait', 'oignon'});
    expect(analytics.events, contains('facture_confirmee'));
  });

  testWidgets('l’écran Photo passe des aliments à la facture', (tester) async {
    await start(tester, at: '/photo', cancel: true);
    expect(photos.picked, [PhotoScanMode.food]);
    await tapText(tester, 'Facture d’épicerie');
    expect(find.textContaining('Photographie ta facture'), findsOneWidget);
    photos.cancel = false;
    await tapText(tester, 'Prendre une photo');
    expect(photos.read, [PhotoScanMode.receipt]);
    expect(find.textContaining('Lu sur la facture'), findsNWidgets(2));
  });

  testWidgets('pas une facture : on dit quoi cadrer', (tester) async {
    await start(
      tester,
      detection: const Detection(ingredientIds: [], trouble: PhotoTrouble.noFood),
    );
    expect(find.textContaining('Aucun aliment sur cette facture'), findsOneWidget);
    expect(analytics.parameters['photo_echouee'], {'raison': 'facture_sans_aliment', 'mode': 'facture'});
    await tapText(tester, 'Utiliser la liste');
    expect(find.byType(CheckboxListTile), findsWidgets);
  });

  testWidgets('Ma cuisine ouvre la facture', (tester) async {
    await start(tester, at: '/ma-cuisine');
    await tapText(tester, 'Scanner une facture d’épicerie');
    expect(photos.picked, [PhotoScanMode.receipt]);
    expect(find.textContaining('Lu sur la facture'), findsNWidgets(2));
  });

  testWidgets('photo masquée à distance : pas de bouton facture', (tester) async {
    await start(tester, at: '/ma-cuisine', photoEnabled: false);
    expect(find.text('Scanner une facture d’épicerie'), findsNothing);
  });

  testWidgets('en anglais', (tester) async {
    await start(tester, lang: Lang.en, shopping: const {'lait': ShoppingItem()});
    expect(find.text('Read on the receipt · Fridge'), findsOneWidget);
    expect(find.text('Also remove from my shopping list'), findsOneWidget);
    await tapText(tester, 'Add 2');
    expect(lists.shopping, isEmpty);
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets('texte à ${(scale * 100).round()} % : rien ne déborde', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester, cancel: true, shopping: const {'lait': ShoppingItem()});
      expect(tester.takeException(), isNull);
      final segments = find.byType(SegmentedButton<PhotoScanMode>);
      expect(tester.getSize(segments).height, greaterThanOrEqualTo(44));
      photos.cancel = false;
      await tapText(tester, 'Prendre une photo');
      await tester.scrollUntilVisible(find.text(_toggle), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text(_toggle), findsOneWidget);
      expect(tester.takeException(), isNull);
      await open(tester, '/ma-cuisine');
      expect(find.text('Scanner une facture d’épicerie'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
