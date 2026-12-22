import 'package:app_cuisine/app/theme.dart';
import 'package:app_cuisine/core/widgets/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

/// The app follows the phone's appearance, and a missing photo never shows a broken image.
void main() {
  testWidgets('le téléphone en mode sombre : l’app passe en sombre, sans débordement', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final context = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(context.palette.ground, Palette.dark.ground);
    expect(Theme.of(context).scaffoldBackgroundColor, Palette.dark.ground);
  });

  testWidgets('le téléphone en mode clair : l’app reste claire', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    expect(context.palette.ground, Palette.light.ground);
  });

  for (final photo in [null, 'assets/photos/absente.jpg', 'ftp://exemple/plat.jpg']) {
    testWidgets('photo « $photo » : un fond dessiné, jamais d’image cassée', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Scaffold(
            body: SizedBox(width: 320, child: DishPhoto(photo: photo)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.restaurant), findsOneWidget);
    });
  }
}
