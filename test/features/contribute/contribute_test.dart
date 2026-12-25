import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/contribute/domain/application.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const _awa = Application(uid: 'awa', nom: 'Awa', pays: 'Mali', cuisine: 'Malienne', exempleDePlat: 'Tiguadèguèna');

void main() {
  testWidgets('candidater : champs exigés, envoi, puis état en attente', (tester) async {
    final applications = FakeApplications();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        applications: applications,
      ),
    );
    await open(tester, '/contribuer');
    await tapText(tester, 'Envoyer ma candidature');
    expect(find.text('À remplir.'), findsNWidgets(4));
    for (final (index, value) in ['Awa', 'Mali', 'Malienne', 'Tiguadèguèna'].indexed) {
      await tester.enterText(find.byType(TextFormField).at(index), value);
    }
    await tapText(tester, 'Envoyer ma candidature');
    expect(applications.mine!.toMap(), _awa.toMap());
    expect(find.textContaining('On te répond bientôt'), findsOneWidget);
  });

  testWidgets('admin : accepter pour une cuisine existante ou nouvelle, refuser', (tester) async {
    final applications = FakeApplications([
      _awa,
      const Application(uid: 'bob', nom: 'Bob', pays: 'Mali', cuisine: 'Malienne', exempleDePlat: 'x'),
      const Application(uid: 'cam', nom: 'Cam', pays: 'Mali', cuisine: 'Malienne', exempleDePlat: 'x'),
    ]);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'a',
          profile: const Profile(roles: Roles(admin: true)),
        ),
        applications: applications,
      ),
    );
    await open(tester, '/admin/candidatures');
    await tapText(tester, 'Accepter');
    TextButton give() => tester.widget<TextButton>(find.widgetWithText(TextButton, 'Donner le rôle'));
    expect(give().onPressed, isNull, reason: 'il manque le drapeau de la nouvelle cuisine');
    await tapText(tester, '🇸🇳 Sénégal');
    await tapText(tester, 'Donner le rôle');
    expect((applications.accepted['awa']! as ExistingCuisine).id, 'senegal');

    await tapText(tester, 'Accepter');
    await tester.enterText(find.widgetWithText(TextField, 'Drapeau (emoji, obligatoire)'), '🇲🇱');
    await tester.pump();
    await tapText(tester, 'Donner le rôle');
    expect((applications.accepted['bob']! as NewCuisine).drapeau, '🇲🇱');

    await tapText(tester, 'Refuser');
    expect(applications.refused, isEmpty, reason: 'demande une confirmation');
    await tapText(tester, 'Confirmer le refus');
    expect(applications.refused, ['cam']);
    expect(find.text('Aucune candidature en attente.'), findsOneWidget);
  });
}
