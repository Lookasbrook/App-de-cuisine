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
  etapes: [
    RecipeStep('Faire mariner le poulet.'),
    RecipeStep('Faire mijoter avec les oignons.'),
  ],
);

void main() {
  testWidgets('entretien cuisinière : question IA, dictée vocale, validation et enregistrement dans le RAG', (tester) async {
    final interview = FakeInterview();
    final dictation = FakeDictation();
    final speaker = FakeSpeaker();
    interview.nextReply = const InterviewReply(
      question: 'À quel feu fais-tu revenir les oignons ?',
      versionRecette: 2,
    );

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
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pump();
    dictation.say('Je fais revenir à feu moyen-doux quinze minutes pour ne pas les brûler.');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
    expect(interview.asked.last.currentQuestion, 'À quel feu fais-tu revenir les oignons ?');
    expect(find.text('Précision à enregistrer dans la base de vérité'), findsOneWidget);

    await tapText(tester, 'Enregistrer dans la base de vérité');
    expect(interview.saved, hasLength(1));
    expect(interview.saved.first.versionRecette, 2);
    expect(interview.saved.first.rubrique, InterviewRubrique.cuisson);
    expect(interview.saved.first.texte, contains('feu moyen-doux'));
    expect(find.textContaining('Précision enregistrée'), findsOneWidget);
  });

  testWidgets('entretien cuisinière : alerte modification de fiche si ingrédient non déclaré', (tester) async {
    final interview = FakeInterview();
    interview.nextReply = const InterviewReply(
      question: 'Ajoutes-tu un autre ingrédient ?',
      versionRecette: 2,
    );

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

    expect(find.text('Ingrédient manquant dans la fiche'), findsOneWidget);
    expect(find.text('Modifier la fiche recette'), findsOneWidget);
    expect(interview.saved, isEmpty);
  });

  testWidgets('entretien cuisinière : Réessayer après échec d’enregistrement relance saveNote sans perdre la note', (tester) async {
    final interview = FakeInterview();
    interview.nextReply = const InterviewReply(
      question: 'Combien de temps laisses-tu mijoter ?',
      versionRecette: 2,
    );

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
    await tapText(tester, 'Enregistrer dans la base de vérité');
    expect(interview.saved, isEmpty);
    expect(find.text('Réessayer'), findsOneWidget);

    // Retry must call saveNote (not ask), preserving the edited note.
    await tapText(tester, 'Réessayer');
    expect(interview.asked.length, asksBeforeSave);
    expect(interview.saved, hasLength(1));
    expect(interview.saved.first.texte, 'Mijoter 20 minutes à couvert.');
  });
}
