import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/core/firebase/feature_flags.dart';
import 'package:app_cuisine/features/agent/data/agent_repository.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// The agent answers from the validated recipe only, by text or by voice, and the cooks make it better.
void main() {
  Finder questionField() => find.widgetWithText(TextField, 'Écris ou dicte ta question');

  Future<void> openQuestion(WidgetTester tester) async {
    await open(tester, '/recette/crepes/cuisiner');
    await tester.tap(find.text('Question'));
    await tester.pumpAndSettle();
  }

  testWidgets('une question écrite : la réponse de la fiche, et un lien vers l’étape citée', (tester) async {
    final agent = FakeAgent()
      ..nextAnswer = const AgentAnswer(questionId: 'q1', reponse: 'Fais chauffer la poêle à feu moyen.', etape: 2);
    final analytics = FakeAnalytics();
    final speaker = FakeSpeaker();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        agent: agent,
        analytics: analytics,
        speaker: speaker,
      ),
    );
    await openQuestion(tester);
    await tester.enterText(questionField(), 'La poêle doit être chaude ?');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();

    expect(agent.asked.single, (recipeId: 'crepes', step: 0, question: 'La poêle doit être chaude ?'));
    expect(find.text('Fais chauffer la poêle à feu moyen.'), findsOneWidget);
    expect(speaker.spoken, isEmpty, reason: 'une question écrite n’est pas lue à voix haute sans le demander');
    expect(analytics.events, containsAll(['agent_question', 'agent_reponse']));

    await tester.tap(find.text('Aller à l’étape 3'));
    await tester.pumpAndSettle();
    expect(find.text('Étape 3 sur 5'), findsOneWidget);
  });

  testWidgets('un minuteur proposé ne part que d’un toucher', (tester) async {
    final agent = FakeAgent()
      ..nextAnswer = const AgentAnswer(questionId: 'q1', reponse: 'Touche le bouton.', etape: 0, minuteur: 600);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        agent: agent,
      ),
    );
    await openQuestion(tester);
    await tester.enterText(questionField(), 'Mets un minuteur de 10 minutes');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 1 : '), findsNothing);
    await tester.tap(find.text('Lancer 10 min'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 1 : '), findsOneWidget);
    await tester.tap(find.byTooltip('Arrêter le minuteur de l’étape 1'));
    await tester.pumpAndSettle();
  });

  testWidgets('un minuteur demandé vise l’étape citée, dit sa vraie durée et laisse à l’étape le sien', (tester) async {
    final agent = FakeAgent()
      ..nextAnswer = const AgentAnswer(questionId: 'q1', reponse: 'Touche le bouton.', etape: 1, minuteur: 90);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        agent: agent,
      ),
    );
    await open(tester, '/recette/crepes/cuisiner');
    await tester.tap(find.text('Étape suivante'));
    await tester.pumpAndSettle();
    final own = find.textContaining('Lancer ');
    expect(own, findsOneWidget, reason: 'l’étape a son propre minuteur');
    await tester.tap(find.text('Question'));
    await tester.pumpAndSettle();
    await tester.enterText(questionField(), 'Mets une minute et demie');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lancer 1 min 30'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 2 : '), findsOneWidget);
    expect(own, findsOneWidget);
    await tester.tap(find.byTooltip('Arrêter le minuteur de l’étape 2'));
    await tester.pumpAndSettle();
  });

  testWidgets('les portions choisies et le fil suivent, même après avoir fermé la fenêtre', (tester) async {
    final agent = FakeAgent();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        agent: agent,
      ),
    );
    Future<void> ask(String question) async {
      await tester.tap(find.text('Question'));
      await tester.pumpAndSettle();
      await tester.enterText(questionField(), question);
      await tester.pump();
      await tester.tap(find.byTooltip('Envoyer'));
      await tester.pumpAndSettle();
    }

    await open(tester, '/recette/crepes/cuisiner?portions=6');
    await ask('Combien de farine ?');
    expect((agent.lastServings, agent.lastPrevious), (6, 0));
    await tester.tapAt(const Offset(200, 10));
    await tester.pumpAndSettle();
    await ask('Et de lait ?');
    expect((agent.lastServings, agent.lastPrevious), (6, 1));
    expect(find.text('Combien de farine ?'), findsOneWidget);
  });

  testWidgets('une question dictée part seule, et la réponse est lue à voix haute', (tester) async {
    final agent = FakeAgent();
    final speaker = FakeSpeaker();
    final dictation = FakeDictation();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        agent: agent,
        speaker: speaker,
        dictation: dictation,
      ),
    );
    await openQuestion(tester);
    await tester.tap(find.byTooltip('Poser la question à voix haute'));
    await tester.pump();
    expect(dictation.listening, isTrue);
    dictation.say('combien de citrons', done: false);
    await tester.pump();
    expect(agent.asked, isEmpty, reason: 'on attend la fin de la phrase');
    dictation.say('combien de citrons verts');
    await tester.pumpAndSettle();
    expect(agent.asked.single.question, 'combien de citrons verts');
    expect(speaker.spoken, ['Six citrons verts.']);
  });

  testWidgets('sans micro : un message clair, et l’écrit reste possible', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        dictation: FakeDictation(available: false),
      ),
    );
    await openQuestion(tester);
    await tester.tap(find.byTooltip('Poser la question à voix haute'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Le micro n’est pas disponible'), findsOneWidget);
    expect(questionField(), findsOneWidget);
  });

  testWidgets('hors fiche : l’agent le dit et propose de signaler, sans inventer', (tester) async {
    final agent = FakeAgent()
      ..nextAnswer = const AgentAnswer(questionId: 'q1', reponse: 'La fiche ne le dit pas.', horsFiche: true);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        agent: agent,
      ),
    );
    await openQuestion(tester);
    await tester.tap(find.text('Je peux remplacer un ingrédient ?'));
    await tester.pumpAndSettle();
    expect(agent.asked.single.question, 'Je peux remplacer un ingrédient ?');
    expect(find.text('La fiche ne le dit pas.'), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Signaler une erreur')), findsOneWidget);
  });

  testWidgets('quota atteint : le message du serveur, et la cuisson continue', (tester) async {
    final agent = FakeAgent()
      ..nextError = const Failure('Tu as atteint la limite d’aujourd’hui.', reason: 'quota_atteint');
    final analytics = FakeAnalytics();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        agent: agent,
        analytics: analytics,
      ),
    );
    await openQuestion(tester);
    await tester.enterText(questionField(), 'Et maintenant ?');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
    expect(find.text('Tu as atteint la limite d’aujourd’hui.'), findsOneWidget);
    expect(analytics.events, contains('agent_erreur'));
  });

  testWidgets('lire à voix haute : l’étape en cours, puis chaque nouvelle étape, jusqu’à l’arrêt', (tester) async {
    final speaker = FakeSpeaker();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        speaker: speaker,
      ),
    );
    await open(tester, '/recette/crepes/cuisiner');
    await tester.tap(find.text('Lire'));
    await tester.pumpAndSettle();
    expect(speaker.spoken.single, startsWith('Étape 1. '));
    await tester.tap(find.text('Étape suivante'));
    await tester.pumpAndSettle();
    expect(speaker.spoken.last, startsWith('Étape 2. '));
    await tester.tap(find.text('Arrêter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Étape suivante'));
    await tester.pumpAndSettle();
    expect(speaker.spoken, hasLength(2));
  });

  testWidgets('l’agent coupé à distance : plus de bouton, la cuisson reste entière', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        overrides: [agentEnabledProvider.overrideWithValue(false)],
      ),
    );
    await open(tester, '/recette/crepes/cuisiner');
    expect(find.text('Question'), findsNothing);
    expect(find.text('Lire'), findsOneWidget);
  });

  group('la cuisinière note les réponses', () {
    FakeAuth cook() => FakeAuth(
      uid: 'r',
      profile: const Profile(
        nom: 'Awa',
        roles: Roles(ressource: ['senegal']),
      ),
    );
    const question = AgentQuestion(
      id: 'q1',
      recetteId: 'yassa-poulet',
      recetteTitre: 'Yassa au poulet',
      question: 'Combien de citrons ?',
      reponse: 'Deux citrons.',
      etape: 0,
    );

    testWidgets('juste : la réponse devient une référence', (tester) async {
      final agent = FakeAgent(pending: [question]);
      await tester.pumpWidget(testApp(auth: cook(), recipes: FakeRecipes(seedRecipes()), agent: agent));
      await open(tester, '/ressource/assistant');
      expect(find.text('Yassa au poulet, étape 1'), findsOneWidget);
      expect(find.text('« Combien de citrons ? »'), findsOneWidget);
      await tester.tap(find.text('Juste'));
      await tester.pumpAndSettle();
      expect(agent.ratings.single, (id: 'q1', right: true, correction: null));
      expect(find.textContaining('Rien à noter'), findsOneWidget);
    });

    testWidgets('à corriger : la bonne réponse est exigée, puis envoyée', (tester) async {
      final agent = FakeAgent(pending: [question]);
      await tester.pumpWidget(testApp(auth: cook(), recipes: FakeRecipes(seedRecipes()), agent: agent));
      await open(tester, '/ressource/assistant');
      await tester.tap(find.text('À corriger'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer la correction'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Écris la bonne réponse'), findsOneWidget);
      expect(agent.ratings, isEmpty);
      await tester.enterText(find.widgetWithText(TextField, 'La bonne réponse'), 'Six citrons verts, pressés.');
      await tester.tap(find.text('Enregistrer la correction'));
      await tester.pumpAndSettle();
      expect(agent.ratings.single, (id: 'q1', right: false, correction: 'Six citrons verts, pressés.'));
    });

    testWidgets('l’écran s’ouvre depuis le bas du Studio, sans icône à deviner en haut', (tester) async {
      await tester.pumpWidget(testApp(auth: cook(), recipes: FakeRecipes(seedRecipes())));
      await open(tester, '/ressource');
      expect(find.byIcon(Icons.forum_outlined), findsNothing);
      expect(find.byIcon(Icons.flag_outlined), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Vérifier les réponses de l’assistant'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tapText(tester, 'Vérifier les réponses de l’assistant');
      expect(find.textContaining('Rien à noter'), findsOneWidget);
    });

    testWidgets('dicter son explication remplit le champ, à la suite de ce qui est écrit', (tester) async {
      final dictation = FakeDictation();
      await tester.pumpWidget(testApp(auth: cook(), recipes: FakeRecipes(seedRecipes()), dictation: dictation));
      await open(tester, '/ressource/recette/nouvelle?cuisine=senegal');
      await tester.tap(find.text('Raconter ma recette (à la voix)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Le thiakry.');
      await tester.tap(find.text('Appuyer pour parler'));
      await tester.pump();
      dictation.say('Mélange le mil et le lait caillé, ajoute le sucre.');
      await tester.pumpAndSettle();
      expect(find.text('Le thiakry. Mélange le mil et le lait caillé, ajoute le sucre.'), findsOneWidget);
    });
  });
}
