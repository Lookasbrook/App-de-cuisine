import 'dart:typed_data';

import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/core/firebase/feature_flags.dart';
import 'package:app_cuisine/features/capture/data/photo_repository.dart';
import 'package:app_cuisine/features/capture/domain/photo.dart';
import 'package:app_cuisine/features/ingredients/domain/detection.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

final _jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0]);

class _FakePhotos implements PhotoRepository {
  Object? pickError;
  Object? analyseError;
  bool cancel = false;
  Detection detection = const Detection(ingredientIds: ['tomate', 'crevettes'], ignored: 1);
  final sent = <Photo>[];

  @override
  Future<void> wake() async {}

  @override
  Future<Photo?> pick({required bool camera}) async {
    if (pickError case final error?) throw error;
    return cancel ? null : Photo.check(_jpeg);
  }

  @override
  Future<Detection> analyse(Photo photo) async {
    sent.add(photo);
    if (analyseError case final error?) throw error;
    return detection;
  }
}

void main() {
  late _FakePhotos photos;
  late FakeKitchen kitchen;
  late FakeAnalytics analytics;

  /// [setup] runs before the screen opens: the camera starts by itself.
  Future<void> start(WidgetTester tester, [void Function(_FakePhotos photos)? setup]) async {
    photos = _FakePhotos();
    setup?.call(photos);
    kitchen = FakeKitchen();
    analytics = FakeAnalytics();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: kitchen,
        analytics: analytics,
        overrides: [photoRepositoryProvider.overrideWithValue(photos)],
      ),
    );
    await open(tester, '/photo');
  }

  testWidgets('en démonstration, l’écran dit que les aliments ne viennent pas de la photo', (tester) async {
    await start(tester, (p) => p.detection = const Detection(ingredientIds: ['tomate'], demo: true));
    expect(find.textContaining('ils ne viennent pas de ta photo'), findsOneWidget);
    expect(find.textContaining('Voici ce que j’ai vu'), findsNothing);
  });

  testWidgets('la photo précoche, l’utilisateur corrige, puis confirme', (tester) async {
    await start(tester);
    expect(photos.sent, hasLength(1), reason: 'l’appareil photo s’ouvre sans autre toucher');
    expect(find.text('Vu sur la photo'), findsNWidgets(2));
    expect(kitchen.articles, isEmpty, reason: 'rien n’entre dans la cuisine sans confirmation');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Tomate'));
    await tester.pump();
    await tapText(tester, 'Ajouter 1');
    expect(kitchen.articles.keys, {'crevettes'});
    expect(kitchen.articles['crevettes']!.zone, Zone.freezer);
    expect(analytics.events, containsAllInOrder(['photo_prise', 'photo_analysee', 'ingredients_confirmes']));
    expect(analytics.parameters['ingredients_confirmes'], {'nb': 1, 'source': 'photo', 'corriges': 1});
  });

  testWidgets('un doute est montré sans être coché', (tester) async {
    await start(tester, (p) => p.detection = const Detection(ingredientIds: ['tomate'], unsure: ['crevettes']));
    expect(find.text('Vu sur la photo'), findsOneWidget);
    expect(find.text('À vérifier : l’IA hésite'), findsOneWidget);
    await tapText(tester, 'Ajouter 1');
    expect(kitchen.articles.keys, {'tomate'});
  });

  testWidgets('une deuxième photo s’ajoute, sans défaire les corrections', (tester) async {
    await start(tester, (p) => p.detection = const Detection(ingredientIds: ['tomate'], unsure: ['crevettes']));
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Tomate'));
    await tester.pump();
    photos.detection = const Detection(ingredientIds: ['tomate', 'crevettes', 'oignon']);
    await tapText(tester, 'Ajouter une autre photo');
    expect(photos.sent, hasLength(2));
    expect(find.text('À vérifier : l’IA hésite'), findsNothing);
    await tapText(tester, 'Ajouter 2');
    expect(kitchen.articles.keys.toSet(), {'crevettes', 'oignon'});
  });

  testWidgets('une deuxième photo ne coche rien hors de vue', (tester) async {
    await start(tester, (p) => p.detection = const Detection(ingredientIds: ['tomate']));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Frigo'));
    await tester.pumpAndSettle();
    photos.detection = const Detection(ingredientIds: ['riz_long']);
    await tapText(tester, 'Ajouter une autre photo');
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Tout')).selected, isTrue);
    expect(find.text('Vu sur la photo'), findsNWidgets(2));
    expect(find.text('1 aliment de plus sur cette photo.'), findsOneWidget);
  });

  testWidgets('photo trop sombre : on dit quoi faire', (tester) async {
    await start(tester, (p) => p.detection = const Detection(ingredientIds: [], trouble: PhotoTrouble.dark));
    expect(find.textContaining('trop sombre'), findsOneWidget);
    expect(find.text('Reprendre une photo'), findsOneWidget);
  });

  testWidgets('aucun aliment reconnu : la liste prend le relais', (tester) async {
    await start(tester, (p) => p.detection = const Detection(ingredientIds: []));
    expect(find.textContaining('Aucun aliment reconnu'), findsOneWidget);
  });

  testWidgets('panne de l’IA : message et liste à cocher', (tester) async {
    await start(tester, (p) => p.analyseError = const Failure("L'assistant ne répond pas.", reason: 'ia_indisponible'));
    expect(find.text("L'assistant ne répond pas."), findsOneWidget);
    expect(analytics.parameters['photo_echouee'], {'raison': 'ia_indisponible'});
    await tapText(tester, 'Utiliser la liste');
    expect(find.byType(CheckboxListTile), findsWidgets);
  });

  testWidgets('annuler n’est pas une erreur', (tester) async {
    await start(tester, (p) => p.cancel = true);
    expect(find.text('Prendre une photo'), findsOneWidget);
    expect(analytics.events, isNot(contains('photo_echouee')));
  });

  testWidgets('Remote Config peut masquer la photo', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        overrides: [photoEnabledProvider.overrideWithValue(false)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Trouver un plat'), findsOneWidget);
    expect(find.text('Photographier ce que j’ai'), findsNothing);
  });

  test('le format vient du contenu ; taille et formats inconnus refusés', () {
    expect(Photo.check(_jpeg).contentType, 'image/jpeg');
    expect(Photo.check(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])).extension, 'png');
    expect(Photo.check(Uint8List.fromList([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits])).extension, 'webp');
    expect(() => Photo.check(Uint8List.fromList('%PDF-1.7'.codeUnits)), throwsA(isA<Failure>()));
    expect(() => Photo.check(Uint8List(0)), throwsA(isA<Failure>()));
    expect(() => Photo.check(Uint8List(Photo.maxBytes)), throwsA(isA<Failure>()));
  });
}
