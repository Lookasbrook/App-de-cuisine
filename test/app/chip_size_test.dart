import 'package:app_cuisine/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The setup assistant is answered with chips: each must look 44 pt tall, not only be 48 pt to the finger.
void main() {
  testWidgets('puces de réponse : 44 pt de haut à l’œil', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ActionChip(label: const Text('Frigo'), onPressed: () {}),
                FilterChip(label: const Text('Four'), selected: true, onSelected: (_) {}),
              ],
            ),
          ),
        ),
      ),
    );
    for (final chip in [find.byType(ActionChip), find.byType(FilterChip)]) {
      final visible = find.descendant(of: chip, matching: find.byType(Material)).first;
      expect(tester.getSize(visible).height, greaterThanOrEqualTo(44), reason: '$chip');
    }
  });
}
