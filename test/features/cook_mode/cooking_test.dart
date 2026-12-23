import 'package:app_cuisine/core/chime.dart';
import 'package:app_cuisine/core/clock.dart';
import 'package:app_cuisine/features/cook_mode/data/cooking_store.dart';
import 'package:app_cuisine/features/cook_mode/domain/cooking.dart';
import 'package:app_cuisine/features/cook_mode/domain/voice_command.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

class _Chime implements Chime {
  int rings = 0;

  @override
  Future<void> ring() async => rings++;
}

/// Cooking with wet hands: leaving the screen, locking the phone or not touching it must lose nothing.
void main() {
  var now = DateTime(2026, 12, 22, 18);
  final chime = _Chime();
  setUp(() {
    now = DateTime(2026, 12, 22, 18);
    chime.rings = 0;
  });
  List<Override> overrides() => [clockProvider.overrideWithValue(() => now), chimeProvider.overrideWithValue(chime)];

  Future<void> pass(WidgetTester tester, Duration time) async {
    now = now.add(time);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cook(
    WidgetTester tester, {
    FakeAuth? auth,
    CookingStore? store,
    FakeTimerAlarms? alarms,
    FakeSpeaker? speaker,
    FakeDictation? dictation,
    String path = '/recette/crepes/cuisiner',
  }) async {
    await tester.pumpWidget(
      testApp(
        auth: auth ?? FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        cooking: store,
        timerAlarms: alarms,
        speaker: speaker,
        dictation: dictation,
        overrides: overrides(),
      ),
    );
    await open(tester, path);
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.text('Étape suivante'));
    await tester.pumpAndSettle();
  }

  final launch = find.textContaining(RegExp('^Lancer '));

  group('la cuisson gardée sur l’appareil', () {
    CookingState state({DateTime? at, DateTime? end}) => CookingState(
      progress: CookingProgress(recipeId: 'r', title: 'Riz', at: at ?? now, step: 2, servings: 6, ready: {'riz'}),
      timers: [CookTimer(id: 7, recipeId: 'r', title: 'Riz', step: 1, end: end ?? now.add(const Duration(minutes: 5)))],
    );

    test('revient entière', () {
      final back = CookingState.decode(state().encode('u1'), uid: 'u1', now: now);
      expect((back.progress!.step, back.progress!.servings), (2, 6));
      expect(back.progress!.ready, {'riz'});
      expect(back.timers.single.end, now.add(const Duration(minutes: 5)));
      expect(back.timers.single.rang, isFalse);
    });

    test('jamais pour un autre compte, ni illisible', () {
      expect(CookingState.decode(state().encode('u1'), uid: 'u2', now: now).progress, isNull);
      expect(CookingState.decode('{', uid: 'u1', now: now).timers, isEmpty);
      expect(CookingState.decode('{"uid":"u1","recette":{"id":3}}', uid: 'u1', now: now).progress, isNull);
    });

    test('oubliée le lendemain, sauf si ça cuit encore', () {
      final old = now.subtract(const Duration(hours: 30));
      expect(
        CookingState.decode(
          state(at: old, end: old).encode('u1'),
          uid: 'u1',
          now: now,
        ).progress,
        isNull,
      );
      expect(
        CookingState.decode(
          state(at: old).encode('u1'),
          uid: 'u1',
          now: now,
        ).progress,
        isNotNull,
      );
    });

    test('un minuteur fini app fermée ne sonne pas une seconde fois', () {
      final text = state(end: now.subtract(const Duration(minutes: 1))).encode('u1');
      expect(CookingState.decode(text, uid: 'u1', now: now).timers.single.rang, isTrue);
    });
  });

  test('la voix : un mot connu, jamais une conversation', () {
    expect(VoiceCommand.of('Suivant'), VoiceCommand.next);
    expect(VoiceCommand.of('étape précédente'), VoiceCommand.back);
    expect(VoiceCommand.of('Répète, s’il te plaît'), VoiceCommand.repeat);
    expect(VoiceCommand.of('lance le minuteur'), VoiceCommand.timer);
    expect(VoiceCommand.of('arrête le minuteur'), VoiceCommand.stop);
    expect(VoiceCommand.of('next'), VoiceCommand.next);
    expect(VoiceCommand.of('suivant retour'), isNull);
    expect(VoiceCommand.of('et ensuite on ira chez ta grand-mère demain'), isNull);
    expect(VoiceCommand.of(''), isNull);
  });

  testWidgets('sortir de la cuisson ne perd ni l’étape ni le minuteur, et il sonne ailleurs', (tester) async {
    final alarms = FakeTimerAlarms();
    await cook(tester, alarms: alarms);
    await next(tester);
    await tester.tap(launch);
    await tester.pump();
    expect(alarms.asked, 1);
    expect(alarms.scheduled.single.body, 'Étape 2 : c’est l’heure !');
    await open(tester, '/');
    expect(find.text('Reprendre à l’étape 2'), findsOneWidget);
    expect(find.textContaining('Étape 2 : '), findsOneWidget);
    await pass(tester, const Duration(hours: 3));
    await tester.pump();
    expect(find.text('Étape 2 : c’est l’heure !'), findsOneWidget);
    expect(chime.rings, 1);
    // Again and again until someone comes.
    for (var i = 0; i < 9; i++) {
      await pass(tester, const Duration(seconds: 1));
    }
    expect(chime.rings, 3);
    await tester.tap(find.text('Étape 2 : c’est l’heure !'));
    await tester.pump();
    for (var i = 0; i < 9; i++) {
      await pass(tester, const Duration(seconds: 1));
    }
    expect(chime.rings, 3);
    expect(alarms.scheduled, isEmpty);
    await tester.tap(find.text('Reprendre à l’étape 2'));
    await tester.pumpAndSettle();
    expect(find.text('Étape 2 sur 5'), findsOneWidget);
  });

  testWidgets('l’app se tait quand le téléphone sonne lui-même', (tester) async {
    await cook(tester, alarms: FakeTimerAlarms(rings: true));
    await next(tester);
    await tester.tap(launch);
    await tester.pumpAndSettle();
    await pass(tester, const Duration(hours: 3));
    await tester.pump();
    expect(find.text('Étape 2 : c’est l’heure !'), findsOneWidget);
    expect(chime.rings, 0);
    await tester.tap(find.byTooltip('Arrêter le minuteur de l’étape 2'));
    await tester.pump();
    expect(find.textContaining('c’est l’heure'), findsNothing);
  });

  testWidgets('sans autorisation, le minuteur part quand même et c’est dit une fois', (tester) async {
    await cook(tester, alarms: FakeTimerAlarms(allowed: false));
    await next(tester);
    await tester.tap(launch);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('qu’avec l’app ouverte'), findsOneWidget);
    expect(find.byTooltip('Arrêter le minuteur de l’étape 2'), findsOneWidget);
  });

  testWidgets('une minute de plus, et un doigt sur la croix ne perd pas un minuteur en cours', (tester) async {
    final alarms = FakeTimerAlarms();
    await cook(tester, alarms: alarms);
    await next(tester);
    await tester.tap(launch);
    await tester.pumpAndSettle();
    final end = alarms.scheduled.single.at;
    await tester.tap(find.text('+1 min'));
    await tester.pumpAndSettle();
    expect(alarms.scheduled.single.at, end.add(const Duration(minutes: 1)));
    await tester.tap(find.byTooltip('Arrêter le minuteur de l’étape 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Garder'));
    await tester.pumpAndSettle();
    expect(alarms.scheduled, hasLength(1));
    // Rung, then one more minute: from now.
    await pass(tester, const Duration(hours: 3));
    await tester.pump();
    await tester.tap(find.text('+1 min'));
    await tester.pump();
    expect(find.text('Étape 2 : 1:00'), findsOneWidget);
    expect(alarms.scheduled.single.at, now.add(const Duration(minutes: 1)));
  });

  testWidgets('la barre du minuteur ramène à son étape', (tester) async {
    await cook(tester);
    await next(tester);
    await tester.tap(launch);
    await tester.pumpAndSettle();
    await next(tester);
    expect(find.text('Étape 3 sur 5'), findsOneWidget);
    await tester.tap(find.textContaining('Étape 2 : '));
    await tester.pumpAndSettle();
    expect(find.text('Étape 2 sur 5'), findsOneWidget);
  });

  testWidgets('l’app fermée puis rouverte : même étape, mêmes portions, minuteur reprogrammé', (tester) async {
    final store = MemoryCookingStore();
    await cook(tester, store: store, path: '/recette/crepes/cuisiner?portions=8');
    await next(tester);
    await tester.tap(launch);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    final alarms = FakeTimerAlarms();
    await cook(tester, store: store, alarms: alarms);
    expect(find.text('Étape 2 sur 5'), findsOneWidget);
    expect(alarms.scheduled, hasLength(1));
    await tester.tap(find.byTooltip('Ingrédients'));
    await tester.pumpAndSettle();
    expect(find.text('Pour 8 portions'), findsOneWidget);
  });

  testWidgets('la déconnexion efface la cuisson et ses alarmes', (tester) async {
    final (store, alarms, auth) = (MemoryCookingStore(), FakeTimerAlarms(), FakeAuth(uid: 'u1'));
    await cook(tester, store: store, alarms: alarms, auth: auth);
    await next(tester);
    await tester.tap(launch);
    await tester.pumpAndSettle();
    expect(store.text, isNotNull);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(store.text, isNull);
    expect(alarms.scheduled, isEmpty);
  });

  testWidgets('les ingrédients se cochent en les sortant, et restent cochés', (tester) async {
    await cook(tester);
    await tester.tap(find.text('Tout sortir d’abord'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ingrédients sortis : 1 sur '), findsOneWidget);
  });

  testWidgets('« C’est prêt » trop tôt : on revient à la dernière étape', (tester) async {
    await cook(tester);
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    await tester.tap(find.text('C’est prêt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    expect(find.text('Étape 5 sur 5'), findsOneWidget);
  });

  testWidgets('à la voix : l’étape est lue, puis le micro s’ouvre une fois', (tester) async {
    final (speaker, dictation) = (FakeSpeaker(), FakeDictation());
    await cook(tester, speaker: speaker, dictation: dictation);
    await tester.tap(find.text('Lire'));
    await tester.pumpAndSettle();
    expect(dictation.listening, isFalse, reason: 'jamais sans l’avoir demandé');
    expect(speaker.spoken.single, contains('Il te faut'));
    await tester.tap(find.text('Commander à la voix'));
    await tester.pumpAndSettle();
    dictation.say('suivant');
    await tester.pumpAndSettle();
    expect(find.text('Étape 2 sur 5'), findsOneWidget);
    expect(speaker.spoken.last, startsWith('Étape 2. '));
    expect(dictation.listening, isTrue);
    dictation.say('minuteur');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Arrêter le minuteur de l’étape 2'), findsOneWidget);
    expect(dictation.listening, isFalse);
    await tester.tap(find.text('Commander à la voix'));
    await tester.pumpAndSettle();
    dictation.say('passe-moi le sel');
    await tester.pumpAndSettle();
    expect(find.text('Pas compris. Touche pour réessayer.'), findsOneWidget);
    expect(find.text('Étape 2 sur 5'), findsOneWidget);
  });

  testWidgets('micro refusé : c’est dit, et la lecture continue', (tester) async {
    await cook(tester, dictation: FakeDictation(available: false));
    await tester.tap(find.text('Lire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Commander à la voix'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Le micro n’est pas disponible'), findsOneWidget);
  });

  testWidgets('texte à 200 % avec deux minuteurs : tout tient', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await cook(tester, path: '/recette/to-sauce-gombo/cuisiner');
    for (var i = 0; i < 2; i++) {
      await tester.scrollUntilVisible(launch, 60, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      tester.widget<FilledButton>(find.ancestor(of: launch, matching: find.byType(FilledButton))).onPressed!();
      await tester.pumpAndSettle();
      await next(tester);
    }
    expect(find.text('+1 min'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
