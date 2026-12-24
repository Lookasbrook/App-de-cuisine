import 'package:app_cuisine/app/l10n/lang.dart';
import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const _short = Recipe(id: 'r', titre: 'Test', cuisineId: 'q', validee: true, etapes: [RecipeStep('Sers.')]);

/// The average says something or says nothing; a rating is one tap, and can change.
void main() {
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 300, scrollable: find.byType(Scrollable).first);
    // Centre it, clear of the pinned « Cuisiner » button.
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
  }

  testWidgets('fiche : la description en haut, la moyenne et le nombre', (tester) async {
    final recipes = seedRecipes();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(recipes),
        ratings: FakeRatings({
          'yassa-poulet': {'a': 5, 'b': 4},
        }),
      ),
    );
    await open(tester, '/recette/yassa-poulet');
    expect(find.text(recipes.firstWhere((r) => r.id == 'yassa-poulet').description!), findsOneWidget);
    expect(find.text('★\u00A04,5\u00A0(2)'), findsOneWidget);
  });

  testWidgets('aucune note, ou moyenne illisible : rien, jamais « 0,0 (0) »', (tester) async {
    for (final ratings in [FakeRatings(), FakeRatings()..summaryError = Exception('panne')]) {
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          recipes: FakeRecipes([_short]),
          ratings: ratings,
        ),
      );
      await open(tester, '/recette/r');
      expect(find.textContaining('★'), findsNothing);
      expect(find.textContaining('(0)'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('noter, être remercié, puis changer d’avis', (tester) async {
    final (ratings, analytics) = (FakeRatings(), FakeAnalytics());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes([_short]),
        ratings: ratings,
        analytics: analytics,
      ),
    );
    await open(tester, '/recette/r');
    await scrollTo(tester, find.text('Noter cette recette'));
    for (var star = 1; star <= 5; star++) {
      final size = tester.getSize(find.byTooltip('$star sur 5'));
      expect(size.shortestSide, greaterThanOrEqualTo(48));
    }
    await tester.tap(find.byTooltip('4 sur 5'));
    await tester.pumpAndSettle();
    expect(ratings.byRecipe['r'], {'u1': 4});
    expect(find.text('Merci pour ta note\u00A0!'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));
    expect(analytics.parameters['recette_notee'], {'recette': 'r', 'note': 4});

    await tester.tap(find.byTooltip('2 sur 5'));
    await tester.pumpAndSettle();
    expect(ratings.byRecipe['r'], {'u1': 2});
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(2));
  });

  testWidgets('une note refusée le dit, sans remercier', (tester) async {
    final ratings = FakeRatings()..nextError = const Failure('Pas de connexion.');
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes([_short]),
        ratings: ratings,
      ),
    );
    await open(tester, '/recette/r');
    await scrollTo(tester, find.text('Noter cette recette'));
    await tester.tap(find.byTooltip('5 sur 5'));
    await tester.pumpAndSettle();
    expect(find.text('Pas de connexion.'), findsOneWidget);
    expect(find.textContaining('Merci'), findsNothing);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
  });

  testWidgets('en anglais, à la fin de la cuisson, texte à 200 %', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final ratings = FakeRatings();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        lang: Lang.en,
        recipes: FakeRecipes([_short]),
        ratings: ratings,
      ),
    );
    await open(tester, '/recette/r/cuisiner');
    await tapText(tester, 'It’s ready');
    await scrollTo(tester, find.text('Rate this recipe'));
    await tester.tap(find.byTooltip('5 out of 5'));
    await tester.pumpAndSettle();
    expect(find.text('Thanks for rating!'), findsOneWidget);
    expect(ratings.byRecipe['r'], {'u1': 5});
    expect(tester.takeException(), isNull);
  });

  testWidgets('où trouver ces épices : la spécialisée d’abord, puis les magasins', (tester) async {
    final analytics = FakeAnalytics();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        analytics: analytics,
      ),
    );
    await open(tester, '/recette/to-sauce-gombo');
    final button = find.text('Où trouver ces épices');
    await scrollTo(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final soumbala = find.textContaining('soumbala, du nététou ou du dawadawa');
    final salt = find.text('Dans tous les supermarchés, au rayon des épices.');
    expect(tester.getTopLeft(soumbala).dy, lessThan(tester.getTopLeft(salt).dy));
    expect(analytics.events, contains('epices_vues'));
    await tapText(tester, 'Voir les magasins près de moi');
    expect(find.text('Où l’acheter'), findsOneWidget);
  });

  testWidgets('une recette sans épice ne montre pas le bouton', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes([_short]),
      ),
    );
    await open(tester, '/recette/r');
    expect(find.textContaining('Où trouver ces'), findsNothing);
  });
}
