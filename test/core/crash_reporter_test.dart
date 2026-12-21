import 'package:app_cuisine/core/firebase/crash_reporter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class _Recorder implements CrashReporter {
  final errors = <Object>[];

  @override
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false}) async => errors.add(error);

  @override
  void testCrash() {}
}

void main() {
  testWidgets('les erreurs Flutter et asynchrones atteignent le service de plantage', (tester) async {
    final flutterHandler = FlutterError.onError;
    final platformHandler = PlatformDispatcher.instance.onError;
    FlutterError.onError = null;
    final recorder = _Recorder();
    installErrorHandlers(recorder);

    FlutterError.onError!(const FlutterErrorDetails(exception: 'ui'));
    final handled = PlatformDispatcher.instance.onError!('async', StackTrace.empty);
    FlutterError.onError = flutterHandler;
    PlatformDispatcher.instance.onError = platformHandler;

    expect(recorder.errors, ['ui', 'async']);
    expect(handled, isTrue);
  });
}
