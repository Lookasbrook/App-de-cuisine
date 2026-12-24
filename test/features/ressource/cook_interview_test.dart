import 'package:app_cuisine/core/lang.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:app_cuisine/features/ressource/interview/data/interview_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const _recipe = Recipe(
  id: 'yassa',
  cuisineId: 'senegal',
  titre: 'Poulet yassa',
  validee: true,
  version: 2,
  etapes: [RecipeStep('Faire mariner le poulet.'), RecipeStep('Faire mijoter avec les oignons.')],
);

const notes = [
  RecipeTruthNote(id: 'a', texte: 'Feu doux.', rubrique: 'cuisson', versionRecette: 2),
  RecipeTruthNote(id: 'b', texte: 'Oignons blonds.', rubrique: 'cuisson', versionRecette: 2),
  RecipeTruthNote(id: 'c', texte: 'Ancien dosage.', rubrique: 'assaisonnement', versionRecette: 1),
];

void main() {
  testWidgets('entretien cuisinière : question, réponse à la voix, relecture et envoi', (tester) async {
    final interview = FakeInterview();
    final dictation = FakeDictation();
    final speaker = FakeSpeaker();
    interview.nextReply = const InterviewReply(question: 'À quel feu fais-tu revenir les oignons ?', versionRecette: 2);

    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'cook1',
          profile: const Profile(roles: Roles(ressource: ['senegal'])),
        ),
        recipes: FakeRecipes([_recipe]),
        interview: interview,
        dictation: dictation,
        speaker: speaker,
      ),
    );
    await open(tester, '/ressource/recette/yassa/affiner');

    expect(find.text('À quel feu fais-tu revenir les oignons ?'), findsOneWidget);
    expect(speaker.spoken, contains('À quel feu fais-tu revenir les oignons ?'));

    // Next AI reply proposes a distilled note
    interview.nextReply = const InterviewReply(
      question: 'Combien de temps laisses-tu mariner idéalement ?',
      noteProposee: 'Faire revenir les oignons à feu moyen-doux 15 min sans les brûler.',
      etape: 1,
      versionRecette: 2,
    );

    // Cook dictates answer by voice
    expect(find.text('Envoyer ma réponse'), findsNothing, reason: 'rien à envoyer encore');
    await tester.tap(find.text('Appuyer pour parler'));
    await tester.pump();
    dictation.say('Je fais revenir à feu moyen-doux quinze minutes pour ne pas les brûler.');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Envoyer ma réponse'));
    await tester.pumpAndSettle();
    expect(interview.asked.last.currentQuestion, 'À quel feu fais-tu revenir les oignons ?');
    expect(find.text('Voilà ce que j’ai compris'), findsOneWidget);

    await tapText(tester, 'Oui, c’est ça : envoyer');
    expect(interview.saved, hasLength(1));
    expect(interview.saved.first.versionRecette, 2);
    expect(interview.saved.first.rubrique, InterviewRubrique.cuisson);
    expect(interview.saved.first.texte, contains('feu moyen-doux'));
    expect(find.text('C’est ajouté. Merci !'), findsOneWidget);
  });

  testWidgets('entretien cuisinière : alerte modification de fiche si ingrédient non déclaré', (tester) async {
    final interview = FakeInterview();
    interview.nextReply = const InterviewReply(question: 'Ajoutes-tu un autre ingrédient ?', versionRecette: 2);

    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'cook1',
          profile: const Profile(roles: Roles(ressource: ['senegal'])),
        ),
        recipes: FakeRecipes([_recipe]),
        interview: interview,
      ),
    );
    await open(tester, '/ressource/recette/yassa/affiner');

    interview.nextReply = const InterviewReply(
      question: 'Autre précision ?',
      modifierRecette: true,
      raisonModification: 'Ajoute la pâte d’arachide dans la liste des ingrédients pour la sécurité allergies.',
      versionRecette: 2,
    );

    await tester.enterText(find.byType(TextField).first, 'Je mets une cuillère de pâte d’arachide.');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();

    expect(find.text('Il manque un ingrédient dans ta recette'), findsOneWidget);
    expect(find.text('Ajouter l’ingrédient'), findsOneWidget);
    expect(interview.saved, isEmpty);
  });

  testWidgets('entretien cuisinière : Réessayer après échec d’enregistrement relance saveNote sans perdre la note', (
    tester,
  ) async {
    final interview = FakeInterview();
    interview.nextReply = const InterviewReply(question: 'Combien de temps laisses-tu mijoter ?', versionRecette: 2);

    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'cook1',
          profile: const Profile(roles: Roles(ressource: ['senegal'])),
        ),
        recipes: FakeRecipes([_recipe]),
        interview: interview,
      ),
    );
    await open(tester, '/ressource/recette/yassa/affiner');

    interview.nextReply = const InterviewReply(
      question: 'Autre précision ?',
      noteProposee: 'Mijoter 20 minutes à couvert.',
      versionRecette: 2,
    );
    await tester.enterText(find.byType(TextField).first, 'Vingt minutes à couvert.');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();

    final asksBeforeSave = interview.asked.length;
    interview.nextError = Exception('réseau');
    await tester.scrollUntilVisible(
      find.text('Oui, c’est ça : envoyer'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Oui, c’est ça : envoyer');
    expect(interview.saved, isEmpty);
    await tester.scrollUntilVisible(find.text('Réessayer'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Réessayer'), findsOneWidget);

    // Retry must call saveNote (not ask), preserving the edited note.
    await tapText(tester, 'Réessayer');
    expect(interview.asked.length, asksBeforeSave);
    expect(interview.saved, hasLength(1));
    expect(interview.saved.first.texte, 'Mijoter 20 minutes à couvert.');
  });

  Future<void> show(WidgetTester tester, FakeInterview interview, {Lang lang = Lang.fr}) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'cook1',
          profile: const Profile(roles: Roles(ressource: ['senegal'])),
        ),
        recipes: FakeRecipes([_recipe]),
        interview: interview,
        lang: lang,
      ),
    );
    await open(tester, '/ressource/recette/yassa/affiner');
  }

  testWidgets('parler librement : le temps défile, l’écran reste allumé et le texte s’ajoute à ce qui est écrit', (
    tester,
  ) async {
    final (dictation, awake) = (FakeDictation(), FakeScreenAwake());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'cook1',
          profile: const Profile(roles: Roles(ressource: ['senegal'])),
        ),
        recipes: FakeRecipes([_recipe]),
        dictation: dictation,
        screenAwake: awake,
      ),
    );
    await open(tester, '/ressource/recette/yassa/affiner');
    await tester.enterText(find.byType(TextField).last, 'Alors.');
    await tester.tap(find.text('Appuyer pour parler'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(dictation.continuous, isTrue);
    expect(awake.on, isTrue);
    expect(find.text('00:03'), findsOneWidget);

    dictation.say('Je marine la veille', done: false);
    await tester.pump();
    expect(find.text('Appuyer quand j’ai fini'), findsOneWidget, reason: 'une pause n’arrête rien');
    await tester.tap(find.text('Appuyer quand j’ai fini'));
    await tester.pumpAndSettle();
    expect(find.text('Alors. Je marine la veille'), findsOneWidget);
    expect(awake.on, isFalse);
    expect(find.text('Appuyer pour parler'), findsOneWidget);
  });

  testWidgets('la note d’une cuisinière attend l’administrateur, et ne compte pas encore', (tester) async {
    final interview = FakeInterview()
      ..nextStatus = 'en_attente'
      ..nextReply = const InterviewReply(question: 'Combien de temps ?', versionRecette: 2);
    await show(tester, interview);
    interview.nextReply = const InterviewReply(
      question: 'À quel feu ?',
      noteProposee: 'Mijoter 20 minutes à couvert.',
      versionRecette: 2,
    );
    await tester.enterText(find.byType(TextField).last, 'Vingt minutes.');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Oui, c’est ça : envoyer');
    expect(find.text('C’est envoyé'), findsOneWidget);
    await tapText(tester, 'Continuer à raconter');
    expect(find.text('À quel feu ?'), findsOneWidget, reason: 'l’entretien continue où il en était');
    expect(find.textContaining('explication ajoutée'), findsNothing);
    final waiting = find.text('En attente de validation');
    await tester.scrollUntilVisible(waiting, 200, scrollable: find.byType(Scrollable).first);
    expect(waiting, findsOneWidget);
  });

  testWidgets('une fois l’explication envoyée, on revient au Studio', (tester) async {
    final interview = FakeInterview()
      ..nextStatus = 'en_attente'
      ..nextReply = const InterviewReply(
        question: 'À quel feu ?',
        noteProposee: 'Mijoter 20 minutes à couvert.',
        versionRecette: 2,
      );
    await show(tester, interview);
    await tapText(tester, 'Oui, c’est ça : envoyer');
    await tapText(tester, 'Retour à mon Studio');
    expect(find.text('Studio Cuisinière'), findsOneWidget);
  });

  testWidgets('aucun mot technique à l’écran pour une cuisinière', (tester) async {
    await show(tester, FakeInterview(notes: notes));
    for (final word in ['IA', 'RAG', 'base de vérité', 'rubrique', 'brouillon', 'statut', 'administrateur']) {
      expect(find.textContaining(RegExp('\\b$word\\b')), findsNothing, reason: word);
    }
  });

  testWidgets('la recette se relit sans quitter l’entretien', (tester) async {
    await show(tester, FakeInterview());
    await tester.scrollUntilVisible(find.text('Voir la recette'), 100, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Faire mariner le poulet.'), findsNothing);
    await tapText(tester, 'Voir la recette');
    expect(find.textContaining('Faire mariner le poulet.'), findsOneWidget);
  });

  testWidgets('passer une question : la suivante arrive, sans réponse inventée ; un échec se rejoue', (tester) async {
    final interview = FakeInterview()
      ..nextReply = const InterviewReply(question: 'Quelle couleur pour les oignons ?', versionRecette: 2);
    await show(tester, interview);

    interview
      ..nextReply = const InterviewReply(question: 'Avec ou sans couvercle ?', versionRecette: 2)
      ..nextError = Exception('réseau');
    await tapText(tester, 'Passer cette question');
    expect(find.text('Quelle couleur pour les oignons ?'), findsOneWidget, reason: 'rien n’est perdu');
    await tapText(tester, 'Réessayer');

    expect(find.text('Avec ou sans couvercle ?'), findsOneWidget);
    expect(find.text('Quelle couleur pour les oignons ?'), findsNothing);
    expect(interview.asked.last.answer, isNull);
    expect(interview.asked.last.currentQuestion, isNull);
    expect(interview.asked.last.historyLength, 1, reason: 'notée une seule fois, même après l’échec');
    expect(interview.saved, isEmpty);
  });

  testWidgets('passer une question garde la note pas encore enregistrée', (tester) async {
    final interview = FakeInterview()
      ..nextReply = const InterviewReply(question: 'Combien de temps ?', versionRecette: 2);
    await show(tester, interview);
    interview.nextReply = const InterviewReply(
      question: 'À quel feu ?',
      noteProposee: 'Mijoter 20 minutes à couvert.',
      etape: 1,
      versionRecette: 2,
    );
    await tester.enterText(find.byType(TextField).first, 'Vingt minutes.');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();

    interview.nextReply = const InterviewReply(question: 'Quelle marmite ?', versionRecette: 3);
    await tester.scrollUntilVisible(find.text('Passer cette question'), 200, scrollable: find.byType(Scrollable).first);
    await tapText(tester, 'Passer cette question');
    expect(find.text('Quelle marmite ?'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Oui, c’est ça : envoyer'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Oui, c’est ça : envoyer');
    final saved = interview.saved.single;
    expect((saved.texte, saved.question, saved.etape), ('Mijoter 20 minutes à couvert.', 'Combien de temps ?', 1));
    expect(saved.versionRecette, 2, reason: 'le serveur doit voir que la recette a changé depuis');
  });

  Finder inChip(String rubrique, Finder what) =>
      find.descendant(of: find.widgetWithText(ChoiceChip, rubrique), matching: what);

  testWidgets('chaque rubrique montre ses notes de la version actuelle, jamais un zéro', (tester) async {
    await show(tester, FakeInterview(notes: notes));
    expect(find.text('Déjà 2 explications ajoutées'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Préparation et cuisson'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(inChip('Préparation et cuisson', find.text('2')), findsOneWidget);
    expect(inChip('Préparation et cuisson', find.byIcon(Icons.check_circle_outline)), findsOneWidget);
    for (final rubrique in ['Ingrédients', 'Épices et goût', 'Garder et servir']) {
      expect(inChip(rubrique, find.byIcon(Icons.check_circle_outline)), findsNothing, reason: rubrique);
    }
    expect(find.text('0'), findsNothing);
  });

  testWidgets('en anglais et à 200 %, l’écran tient et la question reste en français', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final interview = FakeInterview(notes: notes)
      ..nextReply = const InterviewReply(question: 'À quel feu ?', versionRecette: 2);
    await show(tester, interview, lang: Lang.en);
    expect(tester.takeException(), isNull);
    expect(find.text('2 explanations added so far'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Skip this question'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('À quel feu ?'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Method and cooking'), 200, scrollable: find.byType(Scrollable).first);
    expect(inChip('Method and cooking', find.text('2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
