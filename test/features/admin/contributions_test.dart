import 'package:app_cuisine/features/admin/data/contribution_repository.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const _note = Contribution(
  id: 'n1',
  type: Contribution.note,
  recetteId: 'yassa-poulet',
  recetteTitre: 'Yassa au poulet',
  cuisineId: 'senegal',
  rubrique: 'cuisson',
  question: 'À quel feu ?',
  texte: 'Feu doux.',
  etape: 1,
  // No recipe of the seed is that far.
  versionRecette: 99,
  auteurNom: 'Awa',
  noteId: 'n1',
);

const _submitted = Contribution(
  id: 'recette_thiakry',
  type: Contribution.recipe,
  recetteId: 'thiakry',
  recetteTitre: 'Thiakry',
  cuisineId: 'senegal',
  auteurNom: 'Fatou',
);

void main() {
  Widget app(FakeContributions contributions, {Roles roles = const Roles(admin: true)}) => testApp(
    auth: FakeAuth(
      uid: 'a',
      profile: Profile(roles: roles),
    ),
    recipes: FakeRecipes(seedRecipes()),
    contributions: contributions,
  );

  testWidgets('approuver une note corrigée, puis une recette soumise', (tester) async {
    final contributions = FakeContributions([_note, _submitted]);
    await tester.pumpWidget(app(contributions));
    // The queue is a page of the admin space; its count is on the dashboard (admin_test.dart).
    await open(tester, '/admin/approbations');
    expect(find.text('À approuver'), findsOneWidget, reason: 'titre de la page');

    expect(find.text('Awa · Note · Préparation et cuisson · Étape 2'), findsOneWidget);
    expect(find.textContaining('À quel feu ?'), findsOneWidget);
    expect(find.textContaining('La recette a changé depuis cette note'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Feu doux, vingt minutes.');
    await tapText(tester, 'Approuver (ajouter à l’IA)');
    expect(contributions.reviewed, [(id: 'n1', approve: true, texte: 'Feu doux, vingt minutes.')]);

    expect(find.text('Yassa au poulet'), findsNothing);
    expect(find.text('Fatou · Recette soumise'), findsOneWidget);
    await tapText(tester, 'Approuver (ajouter à l’IA)');
    expect(contributions.reviewed.last, (id: 'recette_thiakry', approve: true, texte: null));
    expect(find.text('Rien à approuver pour l’instant.'), findsOneWidget);
  });

  testWidgets('refuser demande une confirmation', (tester) async {
    final contributions = FakeContributions([_note]);
    await tester.pumpWidget(app(contributions));
    await open(tester, '/admin?onglet=approuver');
    await tapText(tester, 'Refuser');
    expect(contributions.reviewed, isEmpty);
    await tapText(tester, 'Confirmer le refus');
    expect(contributions.reviewed, [(id: 'n1', approve: false, texte: null)]);
    expect(contributions.comments, [null], reason: 'le mot est facultatif');
  });

  testWidgets('refuser avec un mot pour la cuisinière', (tester) async {
    final contributions = FakeContributions([_note]);
    await tester.pumpWidget(app(contributions));
    await open(tester, '/admin?onglet=approuver');
    await tapText(tester, 'Refuser');
    await tester.enterText(find.widgetWithText(TextField, 'Un mot pour la cuisinière'), ' Dis-nous combien de temps. ');
    await tapText(tester, 'Confirmer le refus');
    expect(contributions.comments, ['Dis-nous combien de temps.']);
  });

  testWidgets('Studio : ce qui attend est en haut, avec un statut clair et le mot de l’admin', (tester) async {
    const refused = Contribution(
      id: 'n2',
      type: Contribution.note,
      recetteId: 'mafe',
      recetteTitre: 'Mafé',
      statut: Contribution.refused,
      commentaire: 'Dis-nous combien de temps.',
    );
    const approved = Contribution(
      id: 'n3',
      type: Contribution.note,
      recetteId: 'thiou',
      recetteTitre: 'Thiou',
      statut: Contribution.approved,
    );
    await tester.pumpWidget(
      app(FakeContributions([refused, approved, _submitted]), roles: const Roles(ressource: ['senegal'])),
    );
    await open(tester, '/ressource');
    expect(find.text('En attente'), findsOneWidget);
    expect(find.text('Bien reçu\u00A0! Nous traitons tes infos pour enrichir l’assistant.'), findsOneWidget);
    expect(find.text('En attente de validation'), findsOneWidget);
    expect(find.text('À revoir'), findsOneWidget);
    expect(find.text('« Dis-nous combien de temps. »'), findsOneWidget);
    expect(find.text('Validé et ajouté'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Thiakry').first).dy,
      lessThan(tester.getTopLeft(find.text('Mafé').first).dy),
      reason: 'ce qui attend passe en premier',
    );
  });

  testWidgets('un échec garde la note corrigée', (tester) async {
    final contributions = FakeContributions([_note])..nextError = Exception('réseau');
    await tester.pumpWidget(app(contributions));
    await open(tester, '/admin?onglet=approuver');
    await tester.enterText(find.byType(TextField), 'Feu doux, vingt minutes.');
    await tapText(tester, 'Approuver (ajouter à l’IA)');
    expect(contributions.reviewed, isEmpty);
    expect(find.text('Feu doux, vingt minutes.'), findsOneWidget);
  });

  testWidgets('l’accueil et le profil préviennent l’admin, et mènent à la file', (tester) async {
    await tester.pumpWidget(app(FakeContributions([_note, _submitted])));
    await tester.pumpAndSettle();
    await tapText(tester, '2 contributions à approuver');
    expect(find.text('Awa · Note · Préparation et cuisson · Étape 2'), findsOneWidget);

    await open(tester, '/profil');
    await tester.scrollUntilVisible(find.text('Espace admin'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('2 contributions à approuver'), findsOneWidget);
  });

  testWidgets('une cuisinière ne voit pas ce bandeau', (tester) async {
    await tester.pumpWidget(app(FakeContributions([_note]), roles: const Roles(ressource: ['senegal'])));
    await tester.pumpAndSettle();
    expect(find.textContaining('à approuver'), findsNothing);
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets('texte à ${(scale * 100).round()} % : la file d’approbation tient', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(app(FakeContributions([_note, _submitted])));
      await open(tester, '/admin?onglet=approuver');
      expect(tester.takeException(), isNull);
      expect(find.text('Yassa au poulet'), findsOneWidget);
    });
  }
}
