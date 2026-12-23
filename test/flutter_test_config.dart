import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

/// Every widget test runs on a phone-sized screen (412 × 915, like a Pixel 7), not the default 800 × 600.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.implicitView!;
    view
      ..devicePixelRatio = 2.625
      ..physicalSize = const Size(412 * 2.625, 915 * 2.625);
  });
  // A tap that lands on nothing is a test that proves nothing.
  WidgetController.hitTestWarningShouldBeFatal = true;
  await testMain();
}
