import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

/// The phone's back gesture walks back through the tabs and never drops the person out of the app halfway.
void main() {
  testWidgets('retour : la page, puis les onglets d’avant, puis l’accueil', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/');
    Future<bool> back() async {
      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      return handled;
    }

    await tapText(tester, 'Explorer');
    await tapText(tester, 'Courses');
    expect(find.text('Ta liste est vide'), findsOneWidget);
    expect(await back(), isTrue);
    expect(find.text('Le monde dans ta cuisine'), findsOneWidget);
    await tapText(tester, 'Québec');
    expect(find.text('Le monde dans ta cuisine'), findsNothing);
    expect(await back(), isTrue);
    expect(find.text('Le monde dans ta cuisine'), findsOneWidget);
    expect(await back(), isTrue);
    expect(find.textContaining('On mange quoi'), findsOneWidget);
    expect(await back(), isFalse, reason: 'depuis l’accueil, le téléphone reprend la main');
  });
}
