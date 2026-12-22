import 'package:app_cuisine/core/clock.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// In "Ma cuisine", what spoils first sits at the top of its zone, so expired milk is never lost mid-list.
void main() {
  testWidgets('le périmé passe avant le reste dans sa zone', (tester) async {
    final kitchen = FakeKitchen(
      articles: {
        'beurre': const PantryItem(zone: Zone.fridge, peremption: '2026-12-30'),
        'citron': const PantryItem(zone: Zone.fridge),
        'lait': const PantryItem(zone: Zone.fridge, peremption: '2026-12-20'),
      },
    );
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: kitchen,
        overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 12, 21))],
      ),
    );
    await open(tester, '/ma-cuisine');
    await tester.tap(find.text('Liste'));
    await tester.pumpAndSettle();
    final y = [
      for (final name in ['Lait', 'Beurre', 'Citron']) tester.getTopLeft(find.text(name)).dy,
    ];
    expect(y[0] < y[1] && y[1] < y[2], isTrue, reason: 'Lait (périmé), puis Beurre (30 déc.), puis Citron (sans date)');
  });
}
