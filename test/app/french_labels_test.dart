import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

/// Screen readers in Québec hear French system labels, not "Back".
void main() {
  testWidgets('le bouton retour se lit « Retour »', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await tester.pumpAndSettle();
    await tapText(tester, 'Trouver un plat');
    expect(find.byTooltip('Retour'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
  });
}
