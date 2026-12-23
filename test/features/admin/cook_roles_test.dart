import 'package:app_cuisine/features/admin/data/cook_role_repository.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/cuisine_choice/domain/cuisine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  testWidgets('admin : attribuer, modifier et retirer le rôle cuisinière par courriel', (tester) async {
    final cookRoles = FakeCookRoles([
      const CookAccount(uid: 'c1', nom: 'Fatou', email: 'fatou@example.com', cuisines: ['senegal']),
    ]);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'admin',
          profile: const Profile(roles: Roles(admin: true)),
        ),
        cookRoles: cookRoles,
      ),
    );
    await open(tester, '/admin');
    await tapText(tester, 'Cuisinières');
    expect(find.text('Fatou'), findsOneWidget);
    expect(find.text('fatou@example.com'), findsOneWidget);

    // Assign a new cook by email
    await tapText(tester, 'Attribuer le rôle cuisinière');
    await tester.enterText(find.widgetWithText(TextField, 'Courriel du compte'), 'awa@example.com');
    await tapText(tester, '⚜️ Québec');
    await tapText(tester, 'Donner le rôle');
    expect(cookRoles.calls.last.email, 'awa@example.com');
    expect(cookRoles.calls.last.cuisines, ['quebec']);
    expect(find.text('awa@example.com'), findsOneWidget);

    // Edit Fatou and uncheck Senegal -> shows orphan cuisine warning, then saves revocation
    await tester.tap(find.widgetWithText(TextButton, 'Modifier').first);
    await tester.pumpAndSettle();
    await tapText(tester, '🇸🇳 Sénégal');
    expect(find.textContaining('aucune autre cuisinière'), findsOneWidget);
    await tapText(tester, 'Retirer le rôle');
    expect(cookRoles.calls.last.uid, 'c1');
    expect(cookRoles.calls.last.cuisines, isEmpty);
  });

  testWidgets('admin : tous les pays d’Afrique d’un coup, puis pays par pays', (tester) async {
    final cookRoles = FakeCookRoles();
    final base = [for (final c in readSeed('cuisines')) Cuisine.fromMap(c['id'] as String, c)];
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'admin',
          profile: const Profile(roles: Roles(admin: true)),
        ),
        cookRoles: cookRoles,
        cuisines: FakeCuisines(base),
      ),
    );
    await open(tester, '/admin');
    await tapText(tester, 'Cuisinières');
    await tapText(tester, 'Attribuer le rôle cuisinière');
    await tester.enterText(find.widgetWithText(TextField, 'Courriel du compte'), 'awa@example.com');
    await tapText(tester, 'Tous les pays d’Afrique');
    // One of them can still be taken back.
    await tapText(tester, '🇲🇦 Maroc');
    await tapText(tester, 'Donner le rôle');
    expect(cookRoles.calls.last.cuisines.toSet(), {'senegal', 'burkina', 'cote-ivoire', 'cameroun'});
  });

  test('un pays d’Afrique se reconnaît à son drapeau', () {
    final african = {
      for (final c in readSeed('cuisines'))
        if (Cuisine.fromMap(c['id'] as String, c).isAfrican) c['id'],
    };
    expect(african, {'senegal', 'burkina', 'cote-ivoire', 'cameroun', 'maroc'});
    expect(
      const Cuisine(id: 'mali', nom: 'Mali', drapeau: '🇲🇱').isAfrican,
      isTrue,
      reason: 'ajouté plus tard',
    );
    expect(const Cuisine(id: 'quebec', nom: 'Québec', drapeau: '⚜️').isAfrican, isFalse);
    expect(const Cuisine(id: 'x', nom: 'X').isAfrican, isFalse);
  });
}
