import 'dart:io';

import 'package:app_cuisine/core/failure.dart';
import 'package:flutter_test/flutter_test.dart';

/// A message added on the server without its English would show French to an English speaker.
void main() {
  test('chaque message d’erreur du serveur a sa version anglaise', () {
    final direct = RegExp(r'fail\("[a-z_]+", "([^"]+)"');
    final paused = RegExp(r'^  [a-zA-Z]+: "([^"]* fait une pause\.[^"]*)"', multiLine: true);
    final messages = {
      for (final file in Directory('functions/src').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.ts'))
          for (final pattern in [direct, paused])
            for (final match in pattern.allMatches(file.readAsStringSync())) match.group(1)!,
    };
    expect(messages.length, greaterThan(20));
    expect(messages.difference(Failure.serverEnglish.keys.toSet()), isEmpty);
  });
}
