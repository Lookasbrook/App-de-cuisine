import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:app_cuisine/features/suggestions/domain/suggestion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

DishSuggestion _dish(String id) => DishSuggestion(
  recetteId: id,
  cuisineId: 'senegal',
  titre: id,
  temps: 30,
  niveau: Difficulty.easy,
  manquants: const [],
  remplaces: const {},
);

/// The app promises 3 dishes: with fewer validated recipes, it says so instead of leaving a silent gap.
void main() {
  testWidgets('moins de 3 plats : on dit que ce sont toutes les recettes validées', (tester) async {
    final suggestions = FakeSuggestions(Suggestions(plats: [_dish('Yassa'), _dish('Mafé')]));
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        suggestions: suggestions,
      ),
    );
    await open(tester, '/plats?cuisine=senegal');
    final notice = find.textContaining('Ce sont les 2 recettes validées');
    await tester.scrollUntilVisible(notice, 300, scrollable: find.byType(Scrollable).last);
    expect(notice, findsOneWidget);

    suggestions.result = Suggestions(plats: [_dish('A'), _dish('B'), _dish('C')]);
    await open(tester, '/');
    await open(tester, '/plats?cuisine=senegal');
    expect(find.textContaining('recettes validées de cette cuisine'), findsNothing);
  });
}
