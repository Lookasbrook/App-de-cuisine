import 'package:app_cuisine/core/lang.dart';
import 'package:app_cuisine/features/auth/data/firebase_auth_repository.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/profile/domain/food_profile.dart';
import 'package:app_cuisine/features/profile/reminder_planner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// Allergies and diets decide what Ribo may suggest: their storage and their rules must not drift.
void main() {
  final ingredients = {
    for (final i in readSeed('ingredients')) i['id'] as String: Ingredient.fromMap(i['id'] as String, i),
  };

  test('le profil se relit tel quel', () {
    const profile = FoodProfile(
      allergies: {Allergen.peanuts, Allergen.milk},
      diet: Diet.noPork,
      cuisines: {'senegal'},
      excluded: {'champignon'},
      goal: Goal.muscle,
      household: 4,
      level: CookingLevel.beginner,
      reminder: TimeOfDay(hour: 18, minute: 30),
      expiryAlerts: false,
      completed: true,
    );
    expect(FoodProfile.fromMap(profile.toMap()), profile);
    expect(FoodProfile.fromMap(null), const FoodProfile());
  });

  test('chaque ingrédient de départ a ses étiquettes', () {
    for (final i in readSeed('ingredients')) {
      expect(i['allergenes'], isA<List<dynamic>>(), reason: i['id'] as String);
      expect(i.containsKey('animal'), isTrue, reason: i['id'] as String);
    }
  });

  test('allergie et régime écartent les bons ingrédients', () {
    const peanuts = FoodProfile(allergies: {Allergen.peanuts});
    expect(ingredients['beurre_arachide']!.unsafeFor(peanuts), isTrue);
    expect(ingredients['oignon']!.unsafeFor(peanuts), isFalse);
    const veg = FoodProfile(diet: Diet.vegetarian);
    expect(ingredients['poulet_cuisses']!.unsafeFor(veg), isTrue);
    expect(ingredients['oeuf']!.unsafeFor(veg), isFalse);
    expect(Diet.noPork.excludes(AnimalKind.meat), isFalse);
    expect(Diet.pescatarian.excludes(AnimalKind.fish), isFalse);
  });

  test('un ingrédient exclu est écarté, même sans allergie ni régime', () {
    const picky = FoodProfile(excluded: {'champignon'});
    expect(ingredients['champignon']!.unsafeFor(picky), isTrue);
    expect(ingredients['oignon']!.unsafeFor(picky), isFalse);
  });

  test('étiquettes illisibles : écarté pour qui a une restriction, comme sur le serveur', () {
    const peanuts = FoodProfile(allergies: {Allergen.peanuts});
    final untagged = Ingredient.fromMap('mystere', {'nom': 'Mystère'});
    final unknown = Ingredient.fromMap('futur', {
      'nom': 'Futur',
      'allergenes': ['lupin'],
      'animal': null,
    });
    final clean = Ingredient.fromMap('riz', {'nom': 'Riz', 'allergenes': <String>[], 'animal': null});
    expect(untagged.unsafeFor(peanuts), isTrue);
    expect(unknown.unsafeFor(peanuts), isTrue);
    expect(clean.unsafeFor(peanuts), isFalse);
    expect(untagged.unsafeFor(const FoodProfile()), isFalse, reason: 'sans restriction, rien à écarter');
  });

  test('alertes de péremption : un identifiant différent par alerte', () {
    final kitchen = Kitchen(
      articles: {
        for (var i = 0; i < 40; i++)
          'item$i': PantryItem(zone: Zone.fridge, peremption: '2027-01-${(i % 20 + 5).toString().padLeft(2, '0')}'),
      },
    );
    final alerts = ReminderPlanner.expiryAlerts(kitchen, const {}, DateTime(2027, 1, 1), Lang.fr);
    expect(alerts, hasLength(30));
    expect(alerts.map((a) => a.id).toSet(), hasLength(30));
  });

  test('le rappel du jour nomme ce qui est à utiliser vite', () {
    expect(ReminderPlanner.dailyBody(Lang.fr, []), contains('ce qui reste dans ton frigo'));
    expect(ReminderPlanner.dailyBody(Lang.fr, ['Gombo']), startsWith('Gombo est à utiliser vite'));
    expect(
      ReminderPlanner.dailyBody(Lang.en, ['Okra', 'Milk', 'Eggs']),
      startsWith('Okra and Milk should be used soon'),
    );
  });

  test('un profil illisible est inconnu, jamais « sans allergie »', () {
    for (final broken in [
      'texte',
      {'allergies': 'arachides'},
      {
        'allergies': ['inconnu', 'sesame'],
      },
      {'exclus': 'oignon'},
    ]) {
      expect(FoodProfile.fromMap(broken).known, isFalse, reason: '$broken');
    }
  });

  test('profil en partie illisible : ce qui se lit compte encore, et rien n’est donné pour sûr', () {
    final partial = FoodProfile.fromMap({
      'allergies': ['lupin', 'sesame'],
      'regime': 'vegetarien',
    });
    expect(partial.known, isFalse);
    expect(partial.allergies, {Allergen.sesame});
    expect(partial.diet, Diet.vegetarian);
    expect(ingredients['oignon']!.unsafeFor(partial), isTrue);
    expect(FoodProfile.fromMap({'regime': 'fruitarien'}).known, isFalse);
  });

  testWidgets('allergies illisibles : la fiche le dit, sans accuser chaque ingrédient', (tester) async {
    final auth = FakeAuth(
      uid: 'u1',
      profile: const Profile(food: FoodProfile.unknown()),
    );
    await tester.pumpWidget(testApp(auth: auth, recipes: FakeRecipes(seedRecipes())));
    await open(tester, '/recette/crepes');
    expect(find.textContaining('Tes allergies n’ont pas pu être chargées'), findsOneWidget);
    expect(find.textContaining('que tu ne manges pas'), findsNothing);
  });

  test('un compte absent du seul cache du téléphone n’est pas un compte neuf', () {
    final offline = missingProfile(fromCache: true);
    expect(offline.food.known, isFalse);
    expect(offline.needsWelcome, isFalse, reason: 'les questions écraseraient les allergies enregistrées');
    expect(missingProfile(fromCache: false).food.known, isTrue);
    expect(profileOf({'preferences': 'illisible'}).needsWelcome, isFalse);
  });

  Future<void> answer(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'Awa');
    await tester.pumpAndSettle();
    await tapText(tester, '3 ou 4');
    await tapText(tester, 'Végétarien');
    await tapText(tester, 'Prise de masse');
    await tapText(tester, 'Continuer');
    await tapText(tester, 'Sénégal');
    await tapText(tester, 'Continuer');
    await tapText(tester, 'Arachides');
    await tapText(tester, 'Champignon');
    await tapText(tester, 'Continuer');
  }

  testWidgets('accueil avec Ribo : les réponses deviennent le profil, puis l’accueil', (tester) async {
    final auth = FakeAuth(uid: 'u1', profile: const Profile(needsWelcome: true));
    final analytics = FakeAnalytics();
    final reminders = FakeReminders();
    final kitchen = FakeKitchen(
      articles: {'oeuf': const PantryItem(zone: Zone.fridge, peremption: '2027-01-05')},
    );
    await tester.pumpWidget(
      testApp(
        auth: auth,
        analytics: analytics,
        reminders: reminders,
        kitchen: kitchen,
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/');
    expect(find.text('On fait connaissance'), findsOneWidget);
    await answer(tester);

    // A vegetarian is not offered chicken.
    expect(find.text('Cuisses de poulet'), findsNothing);
    await tapText(tester, 'Oignon');
    await tapText(tester, 'Œuf');
    await tapText(tester, 'Continuer avec 2 ingrédients');
    // The third preset is 18:00, whatever the locale's time format.
    await tester.tap(find.byIcon(Icons.nightlight_outlined));
    await tester.pumpAndSettle();
    expect(reminders.calls, contains('permission'));
    expect(find.text('À table, Awa !'), findsOneWidget);
    expect(kitchen.writes, 0, reason: 'rien n’entre dans la cuisine avant la confirmation');
    await tapText(tester, 'Voir mes plats');

    expect(auth.calls, containsAll(['food']));
    final food = auth.currentProfile.food;
    expect(auth.currentProfile.nom, 'Awa');
    expect(food.allergies, {Allergen.peanuts});
    expect(food.diet, Diet.vegetarian);
    expect(food.excluded, {'champignon'});
    expect(food.goal, Goal.muscle);
    expect(food.cuisines, {'senegal'});
    expect(food.household, 4);
    expect(food.reminder, const TimeOfDay(hour: 18, minute: 0));
    expect(food.completed, isTrue);
    expect(kitchen.articles.keys, {'oeuf', 'oignon'});
    expect(kitchen.articles['oeuf']!.peremption, '2027-01-05', reason: 'ce qui était déjà là ne change pas');
    expect(analytics.events, contains('bienvenue_fini'));
    expect(reminders.calls.any((c) => c.startsWith('daily 18:0')), isTrue);
    expect(find.text('On mange quoi, Awa\u00A0?'), findsOneWidget);
  });

  testWidgets('accueil : le retour du téléphone revient à la question d’avant, réponses gardées', (tester) async {
    final auth = FakeAuth(uid: 'u1', profile: const Profile(needsWelcome: true));
    await tester.pumpWidget(testApp(auth: auth, recipes: FakeRecipes(seedRecipes())));
    await open(tester, '/');
    await tapText(tester, 'Continuer sans prénom');
    await tapText(tester, 'Sénégal');
    await tapText(tester, 'Continuer');
    await tapText(tester, 'Lait');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Qu’est-ce qui te fait envie ?'), findsOneWidget);
    await tapText(tester, 'Continuer');
    expect(find.text('Continuer'), findsOneWidget, reason: 'l’allergie est toujours cochée');
    await tapText(tester, 'Plus tard');
    expect(auth.currentProfile.food.allergies, {Allergen.milk});
  });

  testWidgets('accueil : une erreur d’enregistrement se dit et se réessaie', (tester) async {
    final auth = FakeAuth(uid: 'u1', profile: const Profile(needsWelcome: true));
    final kitchen = FakeKitchen()..nextWriteError = Exception('hors ligne');
    await tester.pumpWidget(testApp(auth: auth, kitchen: kitchen, recipes: FakeRecipes(seedRecipes())));
    await open(tester, '/');
    await answer(tester);
    await tapText(tester, 'Oignon');
    await tapText(tester, 'Continuer avec 1 ingrédient');
    await tapText(tester, 'Non merci');
    await tapText(tester, 'Voir mes plats');
    expect(auth.calls, isNot(contains('food')));
    expect(find.text('À table, Awa !'), findsOneWidget);
    await tapText(tester, 'Voir mes plats');
    expect(auth.currentProfile.food.completed, isTrue);
    expect(kitchen.articles.keys, {'oignon'});
  });

  testWidgets('un lien ouvert avant les questions s’ouvre après elles', (tester) async {
    final auth = FakeAuth(uid: 'u1', profile: const Profile(needsWelcome: true));
    await tester.pumpWidget(testApp(auth: auth, recipes: FakeRecipes(seedRecipes())));
    await open(tester, '/recette/crepes');
    await tapText(tester, 'Plus tard');
    expect(find.text('Crêpes au sirop d’érable'), findsWidgets);
    expect(find.textContaining('On mange quoi'), findsNothing);
  });

  testWidgets('« Plus tard » ne repose pas la question', (tester) async {
    final auth = FakeAuth(uid: 'u1', profile: const Profile(needsWelcome: true));
    await tester.pumpWidget(testApp(auth: auth, recipes: FakeRecipes(seedRecipes())));
    await open(tester, '/');
    await tapText(tester, 'Plus tard');
    expect(auth.currentProfile.food.completed, isTrue);
    expect(find.textContaining('On mange quoi'), findsOneWidget);
  });
}
