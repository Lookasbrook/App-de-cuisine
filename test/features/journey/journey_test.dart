import 'package:app_cuisine/core/chime.dart';
import 'package:app_cuisine/core/clock.dart';
import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/features/cuisine_choice/domain/cuisine.dart';
import 'package:app_cuisine/features/home/ui/home_screen.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:app_cuisine/features/suggestions/domain/suggestion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const _crepes = DishSuggestion(
  recetteId: 'crepes',
  cuisineId: 'quebec',
  titre: 'Crêpes',
  temps: 30,
  niveau: Difficulty.easy,
  manquants: ['lait'],
  remplaces: {'beurre': 'margarine'},
  aUtiliserVite: ['oeuf'],
  fonctionsManquantes: ['cuire_plaque'],
);

class _FakeChime implements Chime {
  int rings = 0;

  @override
  Future<void> ring() async => rings++;
}

void main() {
  Future<void> check(WidgetTester tester, String name) async {
    await tester.enterText(find.widgetWithText(TextField, 'Chercher'), name);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, name).first);
    await tester.pumpAndSettle();
  }

  testWidgets('de la cuisine vide au plat terminé, avec un événement par étape', (tester) async {
    final (analytics, kitchen) = (FakeAnalytics(), FakeKitchen());
    final suggestions = FakeSuggestions(const Suggestions(plats: [_crepes]));
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        analytics: analytics,
        kitchen: kitchen,
        suggestions: suggestions,
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Installer ma cuisine'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Installer ma cuisine'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Trouver un plat'), -300, scrollable: find.byType(Scrollable).first);

    await tapText(tester, 'Trouver un plat');
    await check(tester, 'Œuf');
    await check(tester, 'Petits pois');
    expect(kitchen.writes, 0, reason: 'rien n’est enregistré avant la confirmation');
    await tapText(tester, 'Ajouter 2');
    expect(kitchen.articles.keys, {'oeuf', 'petits_pois'});
    expect(kitchen.articles['petits_pois']!.zone, Zone.freezer);

    expect(find.byType(BackButton), findsOneWidget);
    await tapText(tester, 'Québec');
    await tapText(tester, 'Avec ce que j’ai chez moi');
    // The home screen asks too, for every cuisine: the choice made here must reach the search.
    expect(suggestions.asked.nonNulls, ['quebec']);
    expect(find.textContaining('Il manque 1 ingrédient : lait'), findsOneWidget);
    expect(find.text('Margarine à la place de beurre'), findsOneWidget);
    expect(find.text('À utiliser vite : œuf'), findsOneWidget);
    expect(find.text('Il te faudrait : plaque de cuisson'), findsOneWidget);

    await tapText(tester, 'Crêpes');
    expect(find.text('Fiche de démonstration\u00A0: une cuisinière doit encore la valider.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Tu l’as'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Tu l’as'), findsOneWidget);
    await tapText(tester, 'Commencer à cuisiner');
    for (var i = 0; i < 4; i++) {
      await tapText(tester, 'Étape suivante');
    }
    await tapText(tester, 'C’est prêt');
    expect(find.text('Bon appétit !'), findsOneWidget);
    await tapText(tester, 'Œuf');
    await tapText(tester, 'Terminer');
    expect(kitchen.articles.keys, {'petits_pois'});
    expect(find.byType(HomeScreen), findsOneWidget);

    expect(
      analytics.events,
      containsAllInOrder([
        'accueil_vu',
        'ingredients_confirmes',
        'cuisine_choisie',
        'cuisine_ouverte',
        'plats_proposes',
        'plat_choisi',
        'recette_ouverte',
        'cuisson_commencee',
        'cuisson_etape',
        'cuisson_terminee',
        'articles_consommes',
      ]),
    );
  });

  testWidgets('décocher un article l’enlève, sans toucher aux autres', (tester) async {
    final kitchen = FakeKitchen(
      articles: {
        'oeuf': const PantryItem(zone: Zone.fridge),
        'lait': const PantryItem(zone: Zone.fridge, quantite: '2 L', peremption: '2027-01-01'),
      },
    );
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: kitchen,
      ),
    );
    await open(tester, '/ingredients');
    await check(tester, 'Œuf');
    await check(tester, 'Beurre');
    await tapText(tester, 'Ajouter 1 et retirer 1');
    expect(kitchen.articles.keys, {'lait', 'beurre'});
    expect(kitchen.articles['lait']!.quantite, '2 L');
  });

  testWidgets('une écriture refusée garde les coches et explique', (tester) async {
    final kitchen = FakeKitchen()..nextWriteError = const Failure('Pas de connexion.');
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: kitchen,
      ),
    );
    await open(tester, '/ingredients');
    await check(tester, 'Beurre');
    await tapText(tester, 'Ajouter 1');
    expect(find.text('Pas de connexion.'), findsOneWidget);
    await tapText(tester, 'Ajouter 1');
    expect(kitchen.articles.keys, {'beurre'});
  });

  testWidgets('plats : aucune recette, recette d’une autre cuisine, erreur puis réessai', (tester) async {
    final suggestions = FakeSuggestions();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        suggestions: suggestions,
      ),
    );
    await open(tester, '/plats?cuisine=senegal');
    expect(find.textContaining('L’app n’en invente pas'), findsOneWidget);

    await open(tester, '/');
    suggestions
      ..result = const Suggestions(plats: [_crepes], aucuneRecettePourCuisine: true)
      ..nextError = Exception('panne');
    await open(tester, '/plats?cuisine=quebec');
    await tapText(tester, 'Réessayer');
    expect(find.textContaining('Voici la plus proche'), findsOneWidget);
    expect(find.text('Crêpes'), findsOneWidget);
  });

  testWidgets('seules les cuisines actives sont proposées', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        cuisines: FakeCuisines(const [
          Cuisine(id: 'a', nom: 'Active'),
          Cuisine(id: 'b', nom: 'Pas prête', actif: false),
        ]),
      ),
    );
    await open(tester, '/cuisines');
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Pas prête'), findsNothing);
    expect(find.text('Surprends-moi'), findsOneWidget);
    expect(Cuisine.fromMap('x', {'nom': 'X', 'actif': true, 'ressourcesIds': <String>[]}).actif, isFalse);
  });

  testWidgets('fiche : portions, substitut possédé, recette retirée en direct', (tester) async {
    final recipes = FakeRecipes(seedRecipes());
    final kitchen = FakeKitchen(articles: {'lime': const PantryItem(zone: Zone.fridge)});
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: recipes,
        kitchen: kitchen,
      ),
    );
    await open(tester, '/recette/yassa-poulet');
    final swap = find.textContaining('tu as lime');
    await tester.scrollUntilVisible(swap, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(swap);
    await tester.pumpAndSettle();
    await tester.tap(swap);
    await tester.pumpAndSettle();
    expect(find.text('Même résultat'), findsOneWidget);
    expect(find.text('tu l’as'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.text('Supermarché'), findsOneWidget);
    final fewer = find.byTooltip('Moins de portions');
    await tester.scrollUntilVisible(fewer, -200, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 200));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(fewer);
      await tester.pumpAndSettle();
    }
    expect(find.text('Pour 1 personne'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('1 ¼'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('1 ¼'), findsOneWidget);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove)).onPressed, isNull);

    recipes.remove('yassa-poulet');
    await tester.pumpAndSettle();
    expect(find.textContaining('n’est plus disponible'), findsOneWidget);
  });

  testWidgets('mode cuisine : minuteur juste après une pause, et recette gardée si elle est retirée', (tester) async {
    var now = DateTime(2026, 12, 21, 18);
    final chime = _FakeChime();
    final recipes = FakeRecipes([
      const Recipe(
        id: 'r',
        titre: 'Test',
        cuisineId: 'q',
        validee: true,
        etapes: [RecipeStep('Mijote.', minuteur: 90), RecipeStep('Sers.')],
      ),
    ]);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: recipes,
        overrides: [clockProvider.overrideWithValue(() => now), chimeProvider.overrideWithValue(chime)],
      ),
    );
    await open(tester, '/recette/r/cuisiner');
    await tester.tap(find.text('Lancer 1:30'));
    await tester.pump();
    expect(find.text('Étape 1 : 1:30'), findsOneWidget);
    recipes.remove('r');
    await tester.tap(find.text('Étape suivante'));
    await tester.pump();
    expect(find.text('Sers.'), findsOneWidget);
    now = now.add(const Duration(seconds: 60));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Étape 1 : 0:30'), findsOneWidget);
    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Étape 1 : c’est l’heure !'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(chime.rings, 1);
    await tester.pumpAndSettle();
  });

  testWidgets('ma cuisine : zones, péremption, retrait, équipement', (tester) async {
    final kitchen = FakeKitchen(
      articles: {
        'lait': const PantryItem(zone: Zone.fridge, peremption: '2026-12-01'),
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
    await tester.tap(find.text('Liste'));
    await tester.pumpAndSettle();
    expect(find.textContaining('périmé depuis'), findsOneWidget);
    expect(find.text('Rien ici.'), findsNothing, reason: 'une place vide se passe de phrase');
    await tester.tap(find.byTooltip('Retirer Lait'));
    await tester.pumpAndSettle();
    expect(kitchen.articles.keys, {'sel'});
    // Removed by mistake: one tap brings it back, date included.
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(kitchen.articles['lait']?.peremption, '2026-12-01');
    await tester.scrollUntilVisible(find.text('Four'), 200, scrollable: find.byType(Scrollable).first);
    await tapText(tester, 'Four');
    expect(kitchen.config!.equipement, ['four']);
  });
}
