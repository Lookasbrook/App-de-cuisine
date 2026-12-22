import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/lists/domain/shopping_item.dart';

import '../../helpers/fakes.dart';

/// What a recipe needs goes to the list in one tap; what was bought goes to the kitchen only when asked.
void main() {
  testWidgets('recette → liste de courses → cuisine', (tester) async {
    final (lists, kitchen, analytics) = (FakeLists(), FakeKitchen(), FakeAnalytics());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        lists: lists,
        kitchen: kitchen,
        analytics: analytics,
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/recette/crepes');
    final add = find.textContaining('Ajouter à ma liste de courses');
    await tester.scrollUntilVisible(add, 300, scrollable: find.byType(Scrollable).first);
    // Centre it, clear of the pinned « Cuisiner » button.
    await Scrollable.ensureVisible(tester.element(add), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(lists.shopping, isNotEmpty);
    expect(lists.shopping.values.every((i) => i.recetteId == 'crepes'), isTrue);
    expect(analytics.events, contains('courses_ajoutees'));
    expect(find.text('Dans ma liste de courses'), findsOneWidget);

    await open(tester, '/courses');
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(kitchen.articles, isEmpty, reason: 'cocher ne range rien sans confirmation');
    await tapText(tester, 'Ranger l’article acheté dans ma cuisine');
    expect(kitchen.articles.keys, hasLength(1));
    final stored = kitchen.articles.keys.single;
    expect(lists.shopping.keys, isNot(contains(stored)), reason: 'rangé, donc retiré de la liste');
    expect(analytics.events, contains('courses_rangees'));
  });

  testWidgets('ranger : garde la date d’un article encore bon, remplace un périmé', (tester) async {
    final kitchen = FakeKitchen(
      articles: {
        'oignon': const PantryItem(zone: Zone.pantry, quantite: '3', peremption: '2999-12-31'),
        'ail': const PantryItem(zone: Zone.pantry, peremption: '2000-01-01'),
      },
    );
    final lists = FakeLists(
      shopping: {
        'oignon': const ShoppingItem(done: true),
        'ail': const ShoppingItem(done: true),
        'citron': const ShoppingItem(done: true),
      },
    );
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        lists: lists,
        kitchen: kitchen,
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/courses');
    await tapText(tester, 'Ranger les 3 achetés dans ma cuisine');
    expect(kitchen.articles['oignon']!.peremption, '2999-12-31', reason: 'encore bon : rien n’est écrasé');
    expect(kitchen.articles['oignon']!.quantite, '3');
    expect(kitchen.articles['ail']!.peremption, isNull, reason: 'périmé : le neuf le remplace');
    expect(kitchen.articles, contains('citron'));
    expect(lists.shopping, isEmpty);
  });

  testWidgets('liste vide : une invitation, pas un écran blanc', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/courses');
    expect(find.text('Ta liste est vide'), findsOneWidget);
  });

  testWidgets('favori : le cœur ajoute, Explorer le montre', (tester) async {
    final lists = FakeLists();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        lists: lists,
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/recette/crepes');
    await tester.tap(find.byTooltip('Ajouter à mes favoris'));
    await tester.pumpAndSettle();
    expect(lists.favourites, ['crepes']);
    await open(tester, '/explorer');
    expect(find.text('Mes plats favoris'), findsOneWidget);
  });
}
