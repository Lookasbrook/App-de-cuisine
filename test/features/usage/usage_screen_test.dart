import 'package:app_cuisine/features/usage/domain/usage.dart';
import 'package:app_cuisine/features/usage/ui/usage_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_cuisine/features/usage/data/usage_repository.dart';

import '../../helpers/fakes.dart';

void main() {
  Future<void> open(WidgetTester tester, FakeUsage usage) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [usageRepositoryProvider.overrideWithValue(usage)],
        child: const MaterialApp(home: UsageScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('an empty period says so', (tester) async {
    await open(tester, FakeUsage());
    expect(find.textContaining('Rien à montrer'), findsOneWidget);
  });

  testWidgets('sections by time, people without a name', (tester) async {
    await open(
      tester,
      FakeUsage()
        ..days = const [
          DayUse(
            person: 'uid-secret',
            day: '2026-12-22',
            sections: {Section.recipe: SectionUse(seconds: 120, visits: 2)},
          ),
        ],
    );
    expect(find.text('Recette'), findsOneWidget);
    expect(find.text('1 personne, 2 min chacune en moyenne'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Personne 1'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('uid-secret'), findsNothing);
  });
}
