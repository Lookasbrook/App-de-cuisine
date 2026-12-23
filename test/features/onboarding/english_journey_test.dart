import 'package:app_cuisine/app/l10n/lang.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// In English, the screens, the catalog and the quantities speak English; recipes stay in their cook's words.
void main() {
  testWidgets('en anglais : accueil, plats, fiche, quantités', (tester) async {
    final kitchen = FakeKitchen(
      config: const KitchenConfig(),
      articles: {
        'oeuf': const PantryItem(zone: Zone.fridge),
        'farine_ble': const PantryItem(zone: Zone.pantry),
      },
    );
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        lang: Lang.en,
        kitchen: kitchen,
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/');
    expect(find.textContaining('What’s cooking'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('Fridge'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Fridge'), findsOneWidget);
    expect(find.text('My kitchen'), findsOneWidget);

    await open(tester, '/recette/crepes?portions=8');
    // Read in English from end to end: the notice only shows for a recipe not translated yet.
    expect(find.textContaining('This recipe is in French'), findsNothing);
    expect(find.text('Maple syrup crêpes'), findsWidgets);
    await tester.scrollUntilVisible(find.text('Egg'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Egg'), findsOneWidget);
    expect(find.textContaining('Easy'), findsOneWidget);
    expect(find.text('Start cooking'), findsOneWidget);
  });

  testWidgets('la langue se change depuis le profil, en deux touchers', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/profil');
    await tester.scrollUntilVisible(find.text('Langue'), 300, scrollable: find.byType(Scrollable).first);
    await tapText(tester, 'Langue');
    await tapText(tester, 'English');
    expect(find.text('Profile'), findsWidgets);
    await tapText(tester, 'Language');
    await tester.tap(find.text('Français').last);
    await tester.pumpAndSettle();
    expect(find.text('Profil'), findsWidgets);
  });

  test('quantités et dates en anglais', () {
    expect(formatQuantity(1250, Unit.gram, Lang.en), '1.25 kg');
    expect(formatQuantity(2, Unit.tablespoon, Lang.en), '2 tbsp');
    expect(formatQuantity(2, Unit.pinch, Lang.en), '2 pinches');
    expect(formatShortDay('2026-12-30', DateTime(2026, 12, 21), Lang.en), 'Dec 30');
    expect(formatShortDay('2027-01-02', DateTime(2026, 12, 21), Lang.en), 'Jan 2, 2027');
  });
}
