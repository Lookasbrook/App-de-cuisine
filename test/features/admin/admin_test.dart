import 'package:app_cuisine/features/admin/domain/admin_dashboard.dart';
import 'package:app_cuisine/features/admin/domain/unknown_appliance.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/app/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

final _board = AdminDashboard(
  candidatures: 2,
  aApprouver: 6,
  signalements: 3,
  validees: 12,
  brouillons: 4,
  comptes: 57,
  ia: const AiState(plafondIaParJour: 1500, aujourdhui: 1300, hier: 900),
  cuisines: const [
    CuisineFigures(
      id: 'senegal',
      nom: 'Sénégal',
      drapeau: '🇸🇳',
      ressources: 1,
      validees: 7,
      brouillons: 1,
      signalements: 3,
    ),
    CuisineFigures(id: 'mali', nom: 'Mali', drapeau: '🇲🇱', actif: false),
  ],
  journal: [
    JournalLine(
      action: 'regler_agent',
      details: const {
        'apres': {'plafondIaParJour': 1500},
      },
      auteurNom: 'Guy',
      creeLe: DateTime(2026, 12, 23, 14, 5),
    ),
  ],
);

Widget _app(FakeAdmin admin, {FakeAnalytics? analytics}) => testApp(
  auth: FakeAuth(
    uid: 'a',
    profile: const Profile(nom: 'Guy', roles: Roles(admin: true)),
  ),
  admin: admin,
  analytics: analytics,
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('web large : menu à gauche, tuiles, IA, cuisines en tableau, journal', (tester) async {
    _size(tester, const Size(1400, 1000));
    final analytics = FakeAnalytics();
    await tester.pumpWidget(_app(FakeAdmin(_board), analytics: analytics));
    await open(tester, '/admin');
    expect(find.byType(Drawer), findsNothing);
    expect(find.text('Espace admin'), findsOneWidget);
    for (final value in ['2', '3', '12', '4', '57']) {
      expect(find.text(value), findsWidgets);
    }
    expect(find.text('Candidatures en attente'), findsOneWidget);
    expect(find.text('À approuver'), findsWidgets, reason: 'la tuile, et le menu sur grand écran');
    expect(find.text('6'), findsOneWidget);
    expect(find.textContaining('1300 appels aujourd’hui sur 1500'), findsOneWidget);
    expect(find.textContaining('Plafond presque atteint'), findsOneWidget);
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('Masquée'), findsOneWidget);
    expect(find.text('Plafond IA : 1500 par jour'), findsOneWidget);
    expect(analytics.events, contains('admin_page_ouverte'));
    expect(analytics.parameters['admin_page_ouverte'], {'page': 'dashboard'});

    await tapText(tester, 'Candidatures en attente');
    expect(find.text('Aucune candidature en attente.'), findsOneWidget);
  });

  testWidgets('téléphone : menu dans un tiroir, cuisines en liste', (tester) async {
    _size(tester, const Size(400, 900));
    await tester.pumpWidget(_app(FakeAdmin(_board)));
    await open(tester, '/admin');
    expect(find.byType(DataTable), findsNothing);
    expect(find.textContaining('7 publiées · 1 brouillons'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tapText(tester, 'Intelligence artificielle');
    expect(find.text('IA en marche'), findsOneWidget);
  });

  testWidgets('états vide et erreur', (tester) async {
    _size(tester, const Size(1400, 1000));
    final admin = FakeAdmin()..error = Exception('réseau');
    await tester.pumpWidget(_app(admin));
    await open(tester, '/admin');
    expect(find.text('Réessayer'), findsOneWidget);
    admin.error = null;
    await tapText(tester, 'Réessayer');
    expect(find.text('Aucune cuisine pour l’instant.'), findsOneWidget);
    expect(find.text('Aucune action de l’admin pour l’instant.'), findsOneWidget);
  });

  testWidgets('IA : couper demande confirmation ; plafond borné', (tester) async {
    _size(tester, const Size(1400, 1000));
    final admin = FakeAdmin(_board);
    await tester.pumpWidget(_app(admin));
    await open(tester, '/admin/ia');
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Couper l’IA pour tout le monde ?'), findsOneWidget);
    await tapText(tester, 'Annuler');
    expect(admin.changes, isEmpty);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tapText(tester, 'Couper l’IA');
    expect(admin.changes.single.agentActif, false);
    expect(find.textContaining('Coupée : aucun appel'), findsOneWidget);

    final save = find.widgetWithText(FilledButton, 'Enregistrer');
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'plafond inchangé');
    await tester.enterText(find.byType(TextField), '200000');
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'au-delà du maximum');
    await tester.enterText(find.byType(TextField), '800');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(admin.changes.last.plafond, 800);
  });

  testWidgets('retour depuis le tableau de bord : le profil, jamais la sortie de l’app', (tester) async {
    _size(tester, const Size(400, 900));
    await tester.pumpWidget(_app(FakeAdmin(_board)));
    await open(tester, '/admin/ia');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dernières actions'), findsOneWidget, reason: 'retour à la page parente');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/profil');
  });

  testWidgets('IA : après enregistrement, la valeur du serveur reste même si le rechargement échoue', (tester) async {
    _size(tester, const Size(1400, 1000));
    final admin = FakeAdmin(_board);
    await tester.pumpWidget(_app(admin));
    await open(tester, '/admin/ia');
    admin.error = Exception('réseau');
    await tester.enterText(find.byType(TextField), '800');
    await tester.pump();
    final save = find.widgetWithText(FilledButton, 'Enregistrer');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.textContaining('sur 800'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'pas de second enregistrement identique');
    expect(admin.changes, hasLength(1));
  });

  testWidgets('cuisines : masquer avec confirmation, retirer, ajouter par courriel ; dernière cuisinière protégée', (
    tester,
  ) async {
    _size(tester, const Size(1400, 1200));
    final admin = FakeAdmin(
      const AdminDashboard(
        cuisines: [
          CuisineFigures(
            id: 'senegal',
            nom: 'Sénégal',
            drapeau: '🇸🇳',
            ressources: 2,
            personnes: [(uid: 'awa', nom: 'Awa'), (uid: 'fatou', nom: 'Fatou')],
          ),
          CuisineFigures(
            id: 'quebec',
            nom: 'Québec',
            drapeau: '🇨🇦',
            ressources: 1,
            personnes: [(uid: 'lise', nom: 'Lise')],
          ),
          CuisineFigures(id: 'mali', nom: 'Mali', drapeau: '🇲🇱', actif: false),
        ],
      ),
    );
    await tester.pumpWidget(_app(admin));
    await open(tester, '/admin/cuisines');

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text('Masquer Sénégal ?'), findsOneWidget);
    await tapText(tester, 'Masquer');
    expect(admin.visibility, {'senegal': false});

    expect(tester.widget<Switch>(find.byType(Switch).at(2)).onChanged, isNull, reason: 'Mali sans cuisinière');
    final removeLise = find.widgetWithText(TextButton, 'Retirer').at(2);
    expect(tester.widget<TextButton>(removeLise).onPressed, isNull, reason: 'seule cuisinière du Québec visible');
    expect(find.textContaining('Seule cuisinière'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Retirer').first);
    await tester.pumpAndSettle();
    await tapText(tester, 'Retirer');
    expect(admin.removed, [('senegal', 'awa')]);

    await tester.tap(find.text('Ajouter une cuisinière').last);
    await tester.pumpAndSettle();
    final give = find.widgetWithText(FilledButton, 'Donner le rôle');
    await tester.enterText(find.byType(TextField), 'pas-un-courriel');
    await tester.pump();
    expect(tester.widget<FilledButton>(give).onPressed, isNull);
    await tester.enterText(find.byType(TextField), ' awa@exemple.ca ');
    await tester.pump();
    await tester.tap(give);
    await tester.pumpAndSettle();
    expect(admin.added, [('mali', 'awa@exemple.ca')]);
  });

  testWidgets('appareils : vide, erreur, puis ajouter le plus fréquent au catalogue', (tester) async {
    _size(tester, const Size(1400, 1000));
    final analytics = FakeAnalytics();
    final admin = FakeAdmin(_board)..error = Exception('réseau');
    await tester.pumpWidget(_app(admin, analytics: analytics));
    await open(tester, '/admin/appareils');
    expect(find.text('Réessayer'), findsOneWidget);

    admin
      ..error = null
      ..unknown = const UnknownAppliances(
        cuisines: 40,
        appareils: [
          UnknownAppliance(nom: 'Couscoussier', personnes: 7, fonctions: ['mijoter']),
          UnknownAppliance(nom: 'Machine à pain', personnes: 1, fonctions: ['cuire_four']),
        ],
      );
    await tapText(tester, 'Réessayer');
    expect(find.textContaining('Compté sur 40 cuisines'), findsOneWidget);
    expect(find.text('7 personnes · Cuisson · Mijoter'), findsOneWidget);
    expect(analytics.parameters['admin_page_ouverte'], {'page': 'appliances'});

    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter').first);
    await tester.pumpAndSettle();
    expect(find.text('Ajouter au catalogue'), findsOneWidget);
    final add = find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.enterText(find.byType(TextField).at(1), 'Couscous steamer');
    await tester.tap(find.widgetWithText(FilterChip, 'Mijoter'));
    await tester.pump();
    expect(tester.widget<FilledButton>(add).onPressed, isNull, reason: 'aucune fonction choisie');
    await tester.tap(find.widgetWithText(FilterChip, 'Cuire le riz'));
    await tester.pump();
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(admin.addedAppliances.single.nom, 'Couscoussier');
    expect(admin.addedAppliances.single.nomEn, 'Couscous steamer');
    expect(admin.addedAppliances.single.fonctions, ['cuire_riz']);
    expect(analytics.events, contains('admin_appareil_ajoute'));
    expect(find.text('Couscoussier'), findsNothing, reason: 'la liste est relue');
    expect(find.text('Machine à pain'), findsOneWidget);

    admin.unknown = const UnknownAppliances(cuisines: 40);
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter').first);
    await tester.pumpAndSettle();
    // Opened from the card: name and functions come filled in.
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Cuire au four')).selected, isTrue);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Ajouter')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Aucun appareil inconnu'), findsOneWidget);
  });
}
