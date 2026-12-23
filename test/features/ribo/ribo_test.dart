import 'dart:async';

import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/features/auth/auth_providers.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/ingredients/ui/ingredient_image.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/profile/domain/food_profile.dart';
import 'package:app_cuisine/features/profile/profile_providers.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:app_cuisine/features/ribo/domain/ribo_message.dart';
import 'package:app_cuisine/features/ribo/ui/ribo_screen.dart';
import 'package:app_cuisine/features/ribo/ui/ribo_thinking.dart';
import 'package:app_cuisine/features/suggestions/domain/suggestion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// The app prepares, the person confirms: nothing changes in the app before a tap.
void main() {
  late FakeRibo ribo;
  late FakeKitchen kitchen;
  late FakeLists lists;
  late FakeAuth auth;
  late FakeAnalytics analytics;
  late FakeSuggestions suggestions;

  Future<void> show(WidgetTester tester, {Map<String, PantryItem> articles = const {}}) async {
    ribo = FakeRibo();
    kitchen = FakeKitchen(articles: articles);
    lists = FakeLists();
    analytics = FakeAnalytics();
    suggestions = FakeSuggestions();
    auth = FakeAuth(
      uid: 'u1',
      profile: const Profile(food: FoodProfile(allergies: {Allergen.milk})),
    );
    await tester.pumpWidget(
      testApp(
        auth: auth,
        ribo: ribo,
        kitchen: kitchen,
        lists: lists,
        analytics: analytics,
        suggestions: suggestions,
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/ribo');
  }

  Future<void> say(WidgetTester tester, String text, RiboReply reply) async {
    ribo.next = reply;
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byTooltip('Chercher'));
    await tester.pumpAndSettle();
  }

  for (final still in [false, true]) {
    testWidgets('attente : le message avance puis reste sur le dernier (animations réduites : $still)', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(disableAnimations: still);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await show(tester);
      final hold = ribo.hold = Completer<void>();
      await tester.enterText(find.byType(TextField), 'une idée ?');
      await tester.pump();
      await tester.tap(find.byTooltip('Chercher'));
      await tester.pump();
      expect(find.text('Ribo regarde ta cuisine…'), findsOneWidget);
      await tester.pump(RiboThinking.step);
      expect(find.text('Je vérifie tes ingrédients…'), findsOneWidget);
      await tester.pump(RiboThinking.step);
      expect(find.text('Je prépare tes idées…'), findsOneWidget);
      await tester.pump(RiboThinking.step * 3);
      expect(find.text('Je prépare tes idées…'), findsOneWidget);
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RiboThinking), findsNothing);
      expect(find.text('Bonjour !'), findsOneWidget);
    });
  }

  testWidgets('exemples et suites : un toucher envoie la phrase, avec un retour tactile', (tester) async {
    final felt = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await show(tester);
    ribo.next = const RiboReply(message: 'Voilà.', suggestions: ['Plus rapide']);
    await tapText(tester, 'Sans porc');
    await tapText(tester, 'Plus rapide');
    expect(ribo.asked.map((a) => a.message), ['Sans porc', 'Plus rapide']);
    expect(felt, ['HapticFeedbackType.selectionClick', 'HapticFeedbackType.selectionClick']);
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('vignettes : 32 dans les puces, 44 dans les remplacements, à ${(scale * 100).round()} %', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      ribo = FakeRibo();
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          ribo: ribo,
          overrides: [
            ingredientImagesProvider.overrideWithValue(const {'tomate', 'citron'}),
          ],
        ),
      );
      await open(tester, '/ribo');
      await say(
        tester,
        'tomates, et sans lime ?',
        const RiboReply(
          message: 'Voilà.',
          actions: [
            RiboAction(RiboActionKind.stock, ids: ['tomate']),
            RiboAction(RiboActionKind.swap, value: 'lime', options: [Substitute('citron', SubstituteLevel.close)]),
          ],
        ),
      );
      Size picture(String id) =>
          tester.getSize(find.byWidgetPredicate((w) => w is IngredientImage && w.id == id, skipOffstage: false));
      expect(picture('tomate'), const Size.square(32));
      expect(picture('citron'), const Size.square(44));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('ranger dans la cuisine : corrigé, puis confirmé', (tester) async {
    await show(
      tester,
      articles: {'oignon': const PantryItem(zone: Zone.fridge, peremption: '2030-01-01')},
    );
    await say(
      tester,
      'J’ai des tomates, des oignons et de l’ail',
      const RiboReply(
        message: 'Je peux les ranger.',
        actions: [
          RiboAction(RiboActionKind.stock, ids: ['tomate', 'oignon', 'ail']),
        ],
      ),
    );
    expect(kitchen.writes, 0, reason: 'rien sans confirmation');
    await tapText(tester, 'Ail');
    await tapText(tester, 'Ranger dans ma cuisine');
    expect(kitchen.articles.keys, {'oignon', 'tomate'});
    expect(kitchen.articles['oignon']!.peremption, '2030-01-01', reason: 'la date déjà notée reste');
    expect(find.text('Rangé dans ta cuisine'), findsOneWidget);
    expect(analytics.events, containsAllInOrder(['ribo_message', 'ribo_reponse', 'ribo_action']));
    expect(analytics.parameters['ribo_message']!.values, everyElement(isA<int>()), reason: 'jamais les mots');
  });

  testWidgets('courses, allergie ajoutée sans perdre les autres, exclusion et objectif', (tester) async {
    await show(tester);
    await say(
      tester,
      'courses',
      const RiboReply(
        message: 'Voilà.',
        actions: [
          RiboAction(RiboActionKind.buy, ids: ['carotte']),
          RiboAction(RiboActionKind.allergy, ids: ['arachides']),
        ],
      ),
    );
    await tapText(tester, 'Ajouter à mes courses');
    await tapText(tester, 'Ajouter à mes allergies');
    await say(
      tester,
      'profil',
      const RiboReply(
        message: 'Autre chose.',
        actions: [
          RiboAction(RiboActionKind.exclude, ids: ['champignon']),
          RiboAction(RiboActionKind.goal, value: 'prise_de_masse'),
        ],
      ),
    );
    await tapText(tester, 'Ne plus m’en proposer');
    await tapText(tester, 'En faire mon objectif');
    expect(lists.shopping.keys, ['carotte']);
    final food = auth.currentProfile.food;
    expect(food.allergies, {Allergen.milk, Allergen.peanuts});
    expect(food.excluded, {'champignon'});
    expect(food.goal, Goal.muscle);
    expect(ribo.asked.last.history, 2, reason: 'la discussion suit');
  });

  testWidgets('ce qui est écarté pour une allergie se voit, sans repartir avec la discussion', (tester) async {
    await show(tester);
    await say(
      tester,
      'du lait',
      const RiboReply(message: 'Il n’y a rien à ajouter ici.', notice: 'J’ai laissé le lait.'),
    );
    expect(find.text('J’ai laissé le lait.'), findsOneWidget);
    expect(find.text('Il n’y a rien à ajouter ici.'), findsOneWidget, reason: 'l’avis reste hors du message');
  });

  testWidgets('une allergie confirmée retire les plats choisis avant elle, et reste confirmée', (tester) async {
    await show(tester);
    await say(
      tester,
      'allergique aux arachides',
      RiboReply(
        message: 'À confirmer.',
        dishes: [
          DishSuggestion.fromMap(const {
            'recetteId': 'mafe-boeuf',
            'titre': 'Mafé de bœuf',
            'cuisineId': 'senegal',
            'temps': 90,
          }),
        ],
        actions: const [
          RiboAction(RiboActionKind.allergy, ids: ['arachides']),
        ],
      ),
    );
    expect(find.text('Mafé de bœuf'), findsOneWidget);
    await tapText(tester, 'Ajouter à mes allergies');
    expect(find.text('Mafé de bœuf'), findsNothing);
    expect(find.text('Ajouté à tes allergies'), findsOneWidget);
  });

  testWidgets('une allergie confirmée après un remplacement garde sa confirmation à l’écran', (tester) async {
    await show(tester);
    await say(
      tester,
      'par quoi remplacer la lime ? et je suis allergique aux arachides',
      const RiboReply(
        message: 'À confirmer.',
        actions: [
          RiboAction(RiboActionKind.swap, value: 'lime', options: [Substitute('citron', SubstituteLevel.close)]),
          RiboAction(RiboActionKind.allergy, ids: ['arachides']),
        ],
      ),
    );
    expect(find.text('Citron'), findsOneWidget);
    await tapText(tester, 'Ajouter à mes allergies');
    expect(find.text('Citron'), findsNothing);
    expect(find.text('Ajouté à tes allergies'), findsOneWidget);
    expect(find.text('Ajouter à mes allergies'), findsNothing);
  });

  test('« avec ça » : seulement les ingrédients d’une photo', () {
    const actions = [
      RiboAction(RiboActionKind.stock, ids: ['tomate']),
      RiboAction(RiboActionKind.buy, ids: ['ail']),
    ];
    expect(const RiboReply(message: 'a', actions: actions, fromPhoto: true).seen, ['tomate']);
    expect(const RiboReply(message: 'a', actions: actions).seen, isEmpty);
  });

  testWidgets('remplacement : jamais ce que la personne évite, et retiré si le profil change', (tester) async {
    await show(tester);
    await say(
      tester,
      'par quoi remplacer l’huile ? et je suis allergique aux arachides',
      const RiboReply(
        message: 'Voici.',
        actions: [
          RiboAction(RiboActionKind.allergy, ids: ['arachides']),
          RiboAction(
            RiboActionKind.swap,
            value: 'huile_vegetale',
            options: [Substitute('beurre', SubstituteLevel.close), Substitute('huile_olive', SubstituteLevel.close)],
          ),
          RiboAction(RiboActionKind.open, value: 'cuisiner:mafe-boeuf'),
        ],
      ),
    );
    expect(find.text('Huile d’olive'), findsOneWidget);
    expect(find.text('Beurre'), findsNothing, reason: 'allergie au lait dans le profil');
    expect(find.text('Ouvrir la recette'), findsOneWidget);
    await tapText(tester, 'Ajouter à mes allergies');
    expect(find.text('Huile d’olive'), findsNothing);
    expect(find.text('Ouvrir la recette'), findsNothing);
  });

  testWidgets('un plat proposé ouvre sa fiche', (tester) async {
    await show(tester);
    await say(
      tester,
      'une idée ?',
      const RiboReply(
        message: 'Des crêpes !',
        dishes: [
          DishSuggestion(
            recetteId: 'crepes',
            cuisineId: 'quebec',
            titre: 'Crêpes du dimanche',
            temps: 30,
            niveau: Difficulty.easy,
          ),
        ],
      ),
    );
    await tapText(tester, 'Crêpes du dimanche');
    expect(find.text('Commencer à cuisiner'), findsOneWidget);
  });

  testWidgets('panne : le message reste, réessayer ne le répète pas', (tester) async {
    await show(tester);
    ribo.nextError = const Failure('Ribo fait une pause.', reason: 'ia_indisponible');
    await say(tester, 'Bonjour', const RiboReply(message: 'Salut !'));
    expect(find.text('Ribo fait une pause.'), findsOneWidget);
    await tapText(tester, 'Réessayer');
    expect(find.text('Salut !'), findsOneWidget);
    expect(find.text('Bonjour'), findsOneWidget);
    expect(ribo.asked.last.history, 0);
  });

  testWidgets('mode démonstration annoncé ; nouvelle recherche vide tout', (tester) async {
    await show(tester);
    await say(tester, 'Bonjour', const RiboReply(message: 'Salut !', demo: true));
    expect(find.textContaining('Mode démonstration'), findsOneWidget);
    await tester.tap(find.byTooltip('Nouvelle recherche'));
    await tester.pumpAndSettle();
    expect(find.text('Qu’est-ce qu’on cuisine ?'), findsOneWidget);
  });

  test('un profil illisible ne remplace jamais le profil enregistré', () async {
    final fake = FakeAuth(uid: 'u1');
    for (final next in [
      const FoodProfile.unknown().copyWith(goal: Goal.muscle),
      const FoodProfile.unknown().copyWith(allergies: {Allergen.fish}, completed: true),
    ]) {
      await expectLater(fake.updateFoodProfile('u1', next), throwsA(isA<Failure>()));
    }
    expect(fake.calls, isEmpty);
  });

  test('profil en erreur : la session le marque comme inconnu', () async {
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        uidProvider.overrideWithValue(const AsyncData('u1')),
        profileProvider('u1').overrideWithValue(AsyncError(StateError('hors ligne'), StackTrace.empty)),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(foodProfileProvider).known, isFalse);
  });

  testWidgets('changer ses allergies redemande les plats', (tester) async {
    await show(tester, articles: {'oignon': const PantryItem(zone: Zone.fridge)});
    await open(tester, '/');
    final before = suggestions.asked.length;
    expect(before, greaterThan(0));
    await auth.updateFoodProfile('u1', const FoodProfile(allergies: {Allergen.fish}, completed: true));
    await tester.pumpAndSettle();
    expect(suggestions.asked.length, greaterThan(before));
  });

  test('remplacement : lu avec ses niveaux, ignoré sans proposition', () {
    final action = RiboAction.fromMap({
      'type': 'remplacer',
      'valeur': 'creme_sure',
      'options': [
        {'ingredientId': 'yogourt_nature', 'niveau': 'proche'},
      ],
    });
    expect((action?.kind, action?.options.single.ingredientId), (RiboActionKind.swap, 'yogourt_nature'));
    expect(RiboAction.fromMap({'type': 'remplacer', 'valeur': 'creme_sure'}), isNull);
    expect(riboRoute('cuisiner:yassa-poulet'), '/recette/yassa-poulet');
    expect(riboRoute('cuisiner:../profil'), isNull);
  });

  test('une action inconnue ou vide n’est pas montrée, un écran inconnu ne s’ouvre pas', () {
    final reply = RiboReply.fromMap({
      'message': 'x',
      'actions': [
        {'type': 'supprimer_compte'},
        {'type': 'exclure', 'ids': <String>[]},
        {'type': 'ouvrir', 'valeur': 'photo'},
      ],
    });
    expect(reply.actions.single.kind, RiboActionKind.open);
    expect(riboRoute('pays:senegal'), '/cuisine/senegal');
    expect(riboRoute('pays:../admin'), isNull);
    expect(riboRoute('/admin'), isNull);
  });
}
