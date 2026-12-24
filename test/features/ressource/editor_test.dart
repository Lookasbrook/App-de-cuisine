import 'package:app_cuisine/app/l10n/lang.dart';
import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/cuisine_choice/domain/cuisine.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:app_cuisine/features/ressource/recipe_editor/domain/recipe_checks.dart';
import 'package:app_cuisine/features/ressource/recipe_editor/domain/structured_recipe.dart';
import 'package:app_cuisine/features/ressource/recipe_editor/structuring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const _draft = Recipe(
  id: 'x',
  titre: 'Thiakry',
  cuisineId: 'senegal',
  ingredients: [RecipeIngredient(ingredientId: 'couscous_mil', quantite: 200, unite: Unit.gram)],
  etapes: [RecipeStep('Cuis le mil.', minuteur: 90)],
  version: 1,
);

void main() {
  FakeAuth cook({String nom = 'Awa'}) => FakeAuth(
    uid: 'r',
    profile: Profile(
      nom: nom,
      roles: const Roles(ressource: ['senegal']),
    ),
  );

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('la ressource ne voit que sa cuisine', (tester) async {
    await tester.pumpWidget(testApp(auth: cook(), recipes: FakeRecipes(seedRecipes())));
    await open(tester, '/ressource');
    expect(find.text('Yassa au poulet'), findsOneWidget);
    expect(find.text('Pâté chinois'), findsNothing);
  });

  testWidgets('en anglais : les écrans de la ressource et ses messages parlent anglais', (tester) async {
    await tester.pumpWidget(testApp(auth: cook(), recipes: FakeRecipes(seedRecipes()), lang: Lang.en));
    await open(tester, '/ressource');
    expect(find.text('My recipes'), findsOneWidget);
    expect(find.text('Yassa au poulet'), findsOneWidget, reason: 'les recettes gardent les mots de la cuisinière');
    expect(publishProblems(_draft, nom: '', knownIngredients: {'couscous_mil'}, lang: Lang.en), [
      'Write your name: it shows on the checked recipe.',
    ]);

    await open(tester, '/ressource/recette/yassa-poulet');
    for (final label in ['Easy', 'Medium', 'Hard', 'An oven']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Facile'), findsNothing);
  });

  testWidgets('créer une recette, l’enregistrer puis la publier', (tester) async {
    final (recipes, analytics) = (FakeRecipes(), FakeAnalytics());
    await tester.pumpWidget(
      testApp(
        auth: cook(nom: ''),
        recipes: recipes,
        analytics: analytics,
      ),
    );
    await open(tester, '/ressource');
    await tapText(tester, 'Écrire une recette');
    await tester.enterText(field('Titre'), 'Riz au lait');
    await tapText(tester, 'Garder pour plus tard');
    expect(recipes.recipes.values.single.validee, isFalse);

    await tapText(tester, 'Valider et publier');
    expect(find.textContaining('Écris ton nom'), findsOneWidget);
    expect(find.textContaining('au moins un ingrédient'), findsOneWidget);
    expect(recipes.recipes.values.single.validee, isFalse);

    await tapText(tester, 'Ajouter un ingrédient');
    await tester.enterText(field('Chercher un ingrédient'), 'riz bris');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riz brisé'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Quantité'), '1,5');
    await tapText(tester, 'Ajouter une étape');
    await tester.enterText(field('Quoi faire'), 'Cuis le riz.');
    await tester.enterText(field('Minuteur (min)'), '20');
    await tester.enterText(field('Ton nom, affiché sur la fiche'), 'Awa D.');
    await tapText(tester, 'Valider et publier');

    final saved = recipes.recipes.values.single;
    expect(saved.validee, isTrue);
    expect(saved.version, 2);
    expect(saved.ingredients.single.quantite, 1.5);
    expect(saved.etapes.single.minuteur, 1200);
    expect(recipes.lastSignature, (uid: 'r', nom: 'Awa D.'));
    expect(analytics.events, containsAll(['recette_enregistree', 'recette_validee']));
  });

  testWidgets('corriger une étape garde la photo, le titre anglais et les autres étapes en anglais', (tester) async {
    final recipes = FakeRecipes(seedRecipes());
    final before = seedRecipes().firstWhere((r) => r.id == 'yassa-poulet');
    await tester.pumpWidget(testApp(auth: cook(), recipes: recipes));
    await open(tester, '/ressource/recette/yassa-poulet');
    final first = find.widgetWithText(TextField, before.etapes.first.texte);
    await tester.ensureVisible(first);
    await tester.enterText(first, 'Une étape réécrite.');
    await tester.pump();
    await tapText(tester, 'Garder pour plus tard (retire la recette de l’app)');
    final after = recipes.recipes['yassa-poulet']!;
    expect((after.photo, after.titreEn, after.astuceEn), (before.photo, before.titreEn, before.astuceEn));
    expect(before.description, isNotNull);
    expect((after.description, after.descriptionEn), (before.description, before.descriptionEn));
    expect(after.etapes.first.texteEn, isNull, reason: 'l’anglais ne dit plus la même chose');
    expect(after.etapes[1].texteEn, before.etapes[1].texteEn);
  });

  testWidgets('un conflit garde la saisie et l’explique', (tester) async {
    final recipes = FakeRecipes([_draft]);
    await tester.pumpWidget(testApp(auth: cook(), recipes: recipes));
    await open(tester, '/ressource/recette/x');
    await tester.enterText(field('Titre'), 'Mon titre');
    recipes.nextError = const Failure("Quelqu'un a modifié cette recette.", reason: 'conflit');
    await tapText(tester, 'Valider et publier');
    expect(find.textContaining("Quelqu'un a modifié"), findsOneWidget);
    expect(find.text('Mon titre'), findsOneWidget);
  });

  testWidgets('quitter avec des changements demande confirmation', (tester) async {
    await tester.pumpWidget(testApp(auth: cook(), recipes: FakeRecipes([_draft])));
    await open(tester, '/ressource/recette/x');
    await tester.enterText(field('Titre'), 'Autre');
    await tester.pump();
    await tester.tap(find.byTooltip('Retour')); // pageBack() looks for the English "Back"
    await tester.pumpAndSettle();
    expect(find.text('Quitter sans enregistrer ?'), findsOneWidget);
    await tapText(tester, 'Rester');
    expect(find.text('Autre'), findsOneWidget);
    await tester.tap(find.byTooltip('Retour')); // pageBack() looks for the English "Back"
    await tester.pumpAndSettle();
    await tapText(tester, 'Quitter');
    expect(find.text('Mes recettes'), findsOneWidget);
  });

  testWidgets('états vide, erreur et recette introuvable', (tester) async {
    final recipes = FakeRecipes();
    await tester.pumpWidget(testApp(auth: cook(), recipes: recipes));
    await open(tester, '/ressource');
    expect(find.text('Aucune recette pour Sénégal.'), findsOneWidget);
    recipes.nextError = Exception('panne');
    await open(tester, '/ressource/recette/absente');
    expect(find.text('Réessayer'), findsOneWidget);
    await tapText(tester, 'Réessayer');
    expect(find.text('Recette introuvable.'), findsOneWidget);
  });

  testWidgets('mettre une explication en fiche : à corriger, jamais enregistrée seule', (tester) async {
    final recipes = FakeRecipes();
    await tester.pumpWidget(
      testApp(
        auth: cook(),
        recipes: recipes,
        overrides: [
          structureRecipeProvider.overrideWithValue(
            (cuisineId, text) async => StructuredRecipe.fromMap(cuisineId, {
              'fiche': {
                'titre': 'Thiou',
                'portionsDeBase': null,
                'temps': 45,
                'niveau': 'facile',
                'ingredients': [
                  {'ingredientId': 'oignon', 'quantite': null, 'unite': null, 'optionnel': false},
                ],
                'etapes': [
                  {'texte': 'Émince.', 'minuteur': null},
                ],
              },
              'aCompleter': ['portionsDeBase', 'ingredients'],
              'nonReconnus': ['baobab'],
            }),
          ),
        ],
      ),
    );
    await open(tester, '/ressource/recette/nouvelle?cuisine=senegal');
    await tapText(tester, 'Raconter ma recette (à la voix)');
    await tester.enterText(find.byType(TextField).last, 'Tu émincés les oignons et tu laisses cuire.');
    await tapText(tester, 'Préparer ma recette');
    expect(find.textContaining('À compléter : les portions, les quantités.'), findsOneWidget);
    expect(find.textContaining('baobab'), findsOneWidget);
    expect(tester.widget<TextField>(field('Portions')).controller!.text, isEmpty);
    expect(recipes.recipes, isEmpty);
    expect(find.text('Raconter ma recette (à la voix)'), findsNothing);
    await tapText(tester, 'Valider et publier');
    expect(find.textContaining('Indique la quantité'), findsOneWidget);
    expect(recipes.recipes, isEmpty);
  });

  testWidgets('soumettre depuis la fiche : brouillon enregistré, puis envoyé à l’admin', (tester) async {
    final (recipes, contributions) = (FakeRecipes([_draft]), FakeContributions());
    await tester.pumpWidget(testApp(auth: cook(), recipes: recipes, contributions: contributions));
    await open(tester, '/ressource/recette/x');
    await tester.enterText(field('Titre'), 'Thiakry de fête');
    await tester.pump();
    await tapText(tester, 'Envoyer ma recette');
    expect(contributions.submitted, ['x']);
    expect(recipes.recipes['x']!.titre, 'Thiakry de fête');
    expect(recipes.recipes['x']!.validee, isFalse, reason: 'seul l’admin publie une recette soumise');
    expect(find.text('C’est envoyé'), findsOneWidget);

    await tapText(tester, 'Retour à mon Studio');
    expect(find.text('Studio Cuisinière'), findsOneWidget);
    expect(find.text('En attente'), findsOneWidget, reason: 'visible tout de suite, en haut');
  });

  testWidgets('« Raconter une nouvelle recette » ouvre directement le micro', (tester) async {
    await tester.pumpWidget(testApp(auth: cook(), recipes: FakeRecipes()));
    await open(tester, '/ressource');
    await tapText(tester, 'Raconter une nouvelle recette (à la voix)');
    expect(find.text('Raconte ta recette'), findsOneWidget);
    expect(find.text('Appuyer pour parler'), findsOneWidget);
  });

  testWidgets('une explication n’est pas perdue si le réseau échoue', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: cook(),
        recipes: FakeRecipes(),
        overrides: [structureRecipeProvider.overrideWithValue((_, _) async => throw Exception('réseau'))],
      ),
    );
    await open(tester, '/ressource/recette/nouvelle?cuisine=senegal&voix=1');
    await tester.enterText(find.byType(TextField).last, 'Tu émincés les oignons et tu laisses cuire.');
    await tapText(tester, 'Préparer ma recette');
    await tapText(tester, 'Raconter ma recette (à la voix)');
    expect(find.text('Tu émincés les oignons et tu laisses cuire.'), findsOneWidget);
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets('texte à ${(scale * 100).round()} % : le Studio et le micro tiennent, avec tous les pays', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final base = [for (final c in readSeed('cuisines')) Cuisine.fromMap(c['id'] as String, c)];
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(
            uid: 'r',
            profile: Profile(
              nom: 'Awa',
              roles: Roles(
                ressource: [
                  for (final c in base)
                    if (c.isAfrican) c.id,
                ],
              ),
            ),
          ),
          recipes: FakeRecipes(seedRecipes()),
          cuisines: FakeCuisines(base),
        ),
      );
      await open(tester, '/ressource');
      expect(tester.takeException(), isNull);
      expect(find.byType(ChoiceChip), findsNWidgets(5));
      expect(tester.getSize(find.byType(ChoiceChip).first).height, greaterThanOrEqualTo(56));
      await tester.scrollUntilVisible(
        find.text('Raconter une nouvelle recette (à la voix)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapText(tester, 'Raconter une nouvelle recette (à la voix)');
      expect(tester.takeException(), isNull);
      expect(find.text('Appuyer pour parler'), findsOneWidget);
    });
  }

  testWidgets('l’admin publie directement, sans rien soumettre', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'a',
          profile: const Profile(roles: Roles(admin: true)),
        ),
        recipes: FakeRecipes([_draft]),
      ),
    );
    await open(tester, '/ressource/recette/x');
    expect(find.text('Valider et publier'), findsOneWidget);
    expect(find.text('Envoyer ma recette'), findsNothing);
  });

  testWidgets('studio : envoyer une recette la montre en attente, une recette publiée s’explique', (tester) async {
    final contributions = FakeContributions();
    final yassa = seedRecipes().firstWhere((r) => r.id == 'yassa-poulet');
    await tester.pumpWidget(testApp(auth: cook(), recipes: FakeRecipes([_draft, yassa]), contributions: contributions));
    await open(tester, '/ressource');
    expect(find.text('Raconter une nouvelle recette (à la voix)'), findsOneWidget);
    expect(find.text('Expliquer comment je la prépare (vocal)'), findsOneWidget);
    expect(find.text('Ce que j’ai envoyé'), findsNothing);
    await tapText(tester, 'Envoyer ma recette');
    expect(contributions.submitted, ['x']);
    expect(find.text('Envoyer ma recette'), findsNothing);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(find.text('Ce que j’ai envoyé'), findsOneWidget);
    expect(find.text('En attente'), findsOneWidget);
    expect(find.text('En attente de validation'), findsWidgets);
  });

  test('vérifications avant publication', () {
    List<String> check(Recipe r) => publishProblems(r, nom: 'Awa', knownIngredients: {'couscous_mil'});
    expect(check(_draft), isEmpty);
    expect(check(const Recipe(id: 'x', titre: ' ', cuisineId: 's', temps: 0)), hasLength(4));
    expect(publishProblems(_draft, nom: '', knownIngredients: {}), hasLength(2));
    expect(parseDecimal('1,5'), 1.5);
    expect(parseDecimal('beaucoup'), isNull);
    expect(parseDecimal('Infinity'), isNull);
    expect(formatDecimal(1.5), '1,5');
    expect(formatDecimal(1200 / 60), '20');
  });

  test('les 5 recettes de départ sont publiables', () {
    final known = {for (final i in readSeed('ingredients')) i['id'] as String};
    for (final recipe in seedRecipes()) {
      expect(
        publishProblems(recipe, nom: 'Awa', knownIngredients: known),
        isEmpty,
        reason: recipe.id,
      );
    }
  });
}
