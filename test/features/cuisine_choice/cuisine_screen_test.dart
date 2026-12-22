import 'package:app_cuisine/features/cuisine_choice/domain/cuisine.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/profile/domain/food_profile.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// A country's page: every dish it is known for, ready or still waiting for a cook.
void main() {
  const quebec = Cuisine(
    id: 'quebec',
    nom: 'Québec',
    drapeau: '⚜️',
    specialites: [
      Specialty(id: 'poutine', nom: 'Poutine', ligne: 'Frites, fromage en grains et sauce brune.'),
      Specialty(id: 'pate-chinois', nom: 'Pâté chinois', recetteId: 'pate-chinois'),
      Specialty(id: 'brouillon', nom: 'Tourtière', recetteId: 'tourtiere'),
    ],
  );
  final recipes = [
    const Recipe(
      id: 'pate-chinois',
      titre: 'Pâté chinois',
      cuisineId: 'quebec',
      temps: 60,
      validee: true,
      ingredients: [RecipeIngredient(ingredientId: 'beurre', quantite: 10, unite: Unit.gram)],
    ),
    const Recipe(id: 'tourtiere', titre: 'Tourtière brouillon', cuisineId: 'quebec', temps: 90),
  ];

  Future<(FakeLists, FakeAnalytics)> show(WidgetTester tester, {FoodProfile food = const FoodProfile()}) async {
    final (lists, analytics) = (FakeLists(), FakeAnalytics());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'u1',
          profile: Profile(food: food),
        ),
        cuisines: FakeCuisines(const [quebec]),
        recipes: FakeRecipes(recipes),
        lists: lists,
        analytics: analytics,
      ),
    );
    await open(tester, '/cuisine/quebec');
    return (lists, analytics);
  }

  testWidgets('les plats prêts d’abord, les autres annoncés « Bientôt »', (tester) async {
    await show(tester);
    expect(find.textContaining('1 plat à cuisiner dès maintenant'), findsOneWidget);
    expect(find.textContaining('2 autres en préparation'), findsOneWidget);
    // A draft never shows its content: only the dish's name and « Bientôt ».
    expect(find.text('Tourtière brouillon'), findsNothing);
    expect(find.text('Bientôt'), findsNWidgets(2));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('À cuisiner maintenant'), lessThan(top('Pâté chinois')));
    expect(top('Pâté chinois'), lessThan(top('Bientôt à table')));
    expect(top('Bientôt à table'), lessThan(top('Poutine')));
  });

  testWidgets('un plat en attente se demande, sans recette inventée', (tester) async {
    final (lists, analytics) = await show(tester);
    await tapText(tester, 'Poutine');
    expect(find.textContaining('une cuisinière doit encore l’écrire'), findsOneWidget);
    await tapText(tester, 'J’ai envie de ce plat');
    expect(lists.wishes, ['poutine']);
    expect(find.text('Dans tes envies'), findsOneWidget);
    expect(analytics.events, containsAll(['cuisine_ouverte', 'plat_en_attente_vu', 'plat_voulu']));
  });

  testWidgets('un plat prêt ouvre sa recette', (tester) async {
    await show(tester);
    await tapText(tester, 'Pâté chinois');
    expect(find.textContaining('1 h'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un plat contenant ce que la personne évite est signalé', (tester) async {
    await show(tester, food: const FoodProfile(excluded: {'beurre'}));
    expect(find.text('Contient ce que tu évites'), findsOneWidget);
  });

  testWidgets('une cuisine inconnue le dit', (tester) async {
    await show(tester);
    await open(tester, '/cuisine/atlantide');
    expect(find.text('Cette cuisine n’est pas encore prête.'), findsOneWidget);
  });
}
