import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/kitchen_setup/data/assistant_repository.dart';
import 'package:app_cuisine/features/kitchen_setup/domain/assistant.dart';
import 'package:app_cuisine/features/kitchen/ui/appliance_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const _installation = {
  'typeCuisine': 'studio',
  'equipement': ['four', 'perso_gaufrier'],
  'zones': ['frigo', 'garde_manger'],
  'appareilsPerso': [
    {
      'id': 'perso_gaufrier',
      'nom': 'Gaufrier',
      'type': 'cuisson',
      'fonctions': ['griller'],
    },
  ],
};

class _Script implements AssistantRepository {
  final answers = <Map<String, Object?>>[];
  Map<String, Object?>? startedWith;
  Object? nextError;

  final _turns = [
    const AssistantTurn(
      step: 'equipement',
      message: 'Tes appareils ?',
      multiple: true,
      choices: [(id: 'four', label: 'Four'), (id: 'plaque', label: 'Plaque'), (id: 'aucun', label: 'Aucun')],
      preselection: ['plaque'],
    ),
    const AssistantTurn(
      step: 'verification',
      message: 'J’enregistre ?',
      choices: [(id: 'oui', label: 'Oui, enregistre')],
      installation: _installation,
    ),
    const AssistantTurn(
      step: 'contenu',
      message: 'On remplit ?',
      choices: [(id: 'liste', label: 'Cocher une liste')],
      installation: _installation,
    ),
    const AssistantTurn(step: 'fin', message: '', choices: [(id: 'liste', label: 'Cocher une liste')]),
  ];

  AssistantTurn _next() {
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    return _turns.removeAt(0);
  }

  @override
  Future<AssistantTurn> start(Map<String, Object?> installation) async {
    startedWith = installation;
    return _next();
  }

  @override
  Future<AssistantTurn> answer(AssistantTurn question, AssistantAnswer answer) async {
    final next = _next();
    answers.add(answer.toMap());
    return next;
  }
}

void main() {
  testWidgets('la cuisine n’est enregistrée qu’après confirmation', (tester) async {
    final (script, kitchen) = (_Script(), FakeKitchen());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: kitchen,
        overrides: [assistantRepositoryProvider.overrideWithValue(script)],
      ),
    );
    await open(tester, '/installation');
    expect(tester.widget<ApplianceGrid>(find.byType(ApplianceGrid)).selected, {'plaque'});
    await tapText(tester, 'Four');
    await tapText(tester, 'Continuer');
    expect(script.answers.last['choix'], ['plaque', 'four']);
    expect(kitchen.writes, 0);

    await tapText(tester, 'Oui, enregistre');
    expect(kitchen.config!.equipement, ['four', 'perso_gaufrier']);
    expect(kitchen.config!.appareilsPerso.single.nom, 'Gaufrier');
    expect(kitchen.config!.zones, {Zone.fridge, Zone.pantry});

    await tapText(tester, 'Cocher une liste');
    expect(find.byType(CheckboxListTile), findsWidgets);
  });

  testWidgets('enregistrement refusé : on ne dit pas que la cuisine est prête', (tester) async {
    final (script, kitchen) = (_Script(), FakeKitchen()..nextWriteError = const Failure('Pas de connexion.'));
    script._turns.removeAt(0);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: kitchen,
        overrides: [assistantRepositoryProvider.overrideWithValue(script)],
      ),
    );
    await open(tester, '/installation');
    await tapText(tester, 'Oui, enregistre');
    expect(find.text('Pas de connexion.'), findsOneWidget);
    expect(find.text('On remplit ?'), findsNothing);
    expect(kitchen.config, isNull);
  });

  testWidgets('panne : réessayer garde la réponse ; « Aucun » exclut le reste', (tester) async {
    final script = _Script();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        overrides: [assistantRepositoryProvider.overrideWithValue(script)],
      ),
    );
    await open(tester, '/installation');
    await tapText(tester, 'Aucun');
    script.nextError = const Failure('Le service ne répond pas.');
    await tapText(tester, 'Continuer');
    expect(find.text('Remplir à la main'), findsOneWidget);
    await tapText(tester, 'Réessayer');
    expect(script.answers.single['choix'], ['aucun']);
    expect(find.text('J’enregistre ?'), findsOneWidget);
  });

  test('refaire l’installation part de la cuisine actuelle', () {
    const config = KitchenConfig(typeCuisine: 'ilot', zones: {Zone.fridge, Zone.pantry}, equipement: ['four']);
    final copy = configFrom(Map<String, dynamic>.from(installationFrom(config)));
    expect(copy.toMap(), config.toMap());
    expect(installationFrom(null), isEmpty);
  });
}
