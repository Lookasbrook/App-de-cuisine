import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

/// People who raise the system text size to 200 % keep a usable app: nothing overflows, labels grow.
void main() {
  for (final scale in [1.3, 2.0]) {
    testWidgets('texte à ${(scale * 100).round()} % : accueil, fiche et mode cuisine sans débordement', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final kitchen = FakeKitchen(
        articles: {
          'lime': const PantryItem(zone: Zone.fridge, quantite: '3'),
          'oeuf': const PantryItem(zone: Zone.fridge, quantite: '12'),
          'riz_long': const PantryItem(zone: Zone.pantry, quantite: '2 kg'),
        },
      );
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          kitchen: kitchen,
          recipes: FakeRecipes(seedRecipes()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.textContaining('Garde-manger'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      // The zone label is drawn at least at the requested size, never shrunk to fit.
      final label = tester.renderObject<RenderParagraph>(find.textContaining('Garde-manger'));
      expect(label.textScaler.scale(14), greaterThanOrEqualTo(14 * scale - 0.01));

      await open(tester, '/recette/yassa-poulet');
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Commencer à cuisiner');
      expect(tester.takeException(), isNull);
      expect(find.text('Étape suivante'), findsOneWidget);
    });
  }
}
