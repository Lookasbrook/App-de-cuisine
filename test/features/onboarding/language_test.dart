import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// The first screen asks for the language, in both languages; the rest of the app then speaks it.
void main() {
  testWidgets('premier lancement : choisir English, la connexion parle anglais', (tester) async {
    final analytics = FakeAnalytics();
    await tester.pumpWidget(testApp(auth: FakeAuth(), analytics: analytics, lang: null));
    await tester.pumpAndSettle();
    expect(find.text('Choisis ta langue'), findsOneWidget);
    expect(find.text('Choose your language'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(analytics.parameters['langue_choisie'], {'langue': 'en'});
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continuer avec Google'), findsNothing);
  });

  testWidgets('premier lancement : choisir Français', (tester) async {
    await tester.pumpWidget(testApp(auth: FakeAuth(), lang: null));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(find.text('Continuer avec Google'), findsOneWidget);
  });
}
