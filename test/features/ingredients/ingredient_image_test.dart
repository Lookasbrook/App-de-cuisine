import 'package:app_cuisine/app/l10n/lang.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/ingredients/ui/ingredient_image.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  Widget app(Set<String> images) => testApp(
    auth: FakeAuth(uid: 'u1'),
    lang: Lang.en,
    kitchen: FakeKitchen(
      config: const KitchenConfig(),
      articles: {'oeuf': const PantryItem(zone: Zone.fridge)},
    ),
    overrides: [ingredientImagesProvider.overrideWithValue(images)],
  );

  Finder imageOf(String id) => find.byWidgetPredicate((w) {
    if (w is! Image) return false;
    final provider = w.image is ResizeImage ? (w.image as ResizeImage).imageProvider : w.image;
    return provider is AssetImage && provider.assetName.endsWith('/$id.webp');
  });

  testWidgets('un ingrédient qui a son image la montre à côté de son nom', (tester) async {
    await tester.pumpWidget(app({'oeuf'}));
    await open(tester, '/ma-cuisine');
    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    expect(find.text('Egg'), findsOneWidget);
    expect(imageOf('oeuf'), findsOneWidget);
  });

  testWidgets('un ingrédient sans image garde la place vide : les noms restent alignés', (tester) async {
    await tester.pumpWidget(app({'beurre'}));
    await open(tester, '/ma-cuisine');
    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    expect(imageOf('oeuf'), findsNothing);
    final slot = find.descendant(of: find.byType(IngredientImage), matching: find.byType(SizedBox));
    expect(tester.getSize(slot.first), const Size(40, 40));
  });

  testWidgets('sans image, la ligne reste comme avant', (tester) async {
    await tester.pumpWidget(app({}));
    await open(tester, '/ma-cuisine');
    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    expect(find.text('Egg'), findsOneWidget);
    expect(find.descendant(of: find.byType(IngredientImage), matching: find.byType(Image)), findsNothing);
  });

  testWidgets('la liste à cocher parle anglais, avec les images', (tester) async {
    await tester.pumpWidget(app({'oeuf'}));
    await open(tester, '/ingredients');
    await tester.enterText(find.byType(TextField).first, 'egg');
    await tester.pumpAndSettle();
    expect(find.text('Egg'), findsOneWidget);
    expect(find.text('Œuf'), findsNothing);
    expect(imageOf('oeuf'), findsOneWidget);
  });
}
