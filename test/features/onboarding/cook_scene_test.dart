import 'package:app_cuisine/features/onboarding/ui/widgets/cook_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  CookPainter painter(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.descendant(of: find.byType(CookScene), matching: find.byType(CustomPaint)))
      .map((c) => c.painter)
      .whereType<CookPainter>()
      .first;

  testWidgets('la personne cuisine, puis se repose à la fin d’une boucle', (tester) async {
    await tester.pumpWidget(testApp(auth: FakeAuth(), lang: null, introSeen: false));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 500));
    expect(painter(tester).time.value, greaterThan(0));
    await tester.pumpAndSettle();
    expect(painter(tester).time.value % 1, 0);
  });

  testWidgets('moins d’animations demandé : une image fixe', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(testApp(auth: FakeAuth(), lang: null, introSeen: false));
    await tester.pumpAndSettle();
    expect(painter(tester).time.value, CookPainter.still(CookAct.chop));
  });
}
