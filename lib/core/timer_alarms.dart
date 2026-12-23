import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase/crash_reporter.dart';

/// One cooking timer as the phone shows it: [title] while it runs, [body] when it rings.
typedef TimerAlarm = ({int id, DateTime at, String title, String body});

/// Rings the cooking timers with the phone locked or another app in front. Nothing goes through a server.
abstract interface class TimerAlarms {
  /// False when the person refused: the timers then ring only with the app open.
  Future<bool> requestPermission();

  /// Replaces every timer; a ringing one that is left out goes quiet.
  /// True when the phone rings by itself even with the app in front, so that the app stays silent.
  Future<bool> sync(List<TimerAlarm> timers, {required String stop});
}

/// Native code in CookingTimers.kt (foreground service) and AppDelegate.swift (AlarmKit, or a notification).
class DeviceTimerAlarms implements TimerAlarms {
  DeviceTimerAlarms([this._report]);

  final void Function(Object error, StackTrace stack)? _report;

  static const _channel = MethodChannel('ribo/timers');

  Future<bool> _call(String method, [Object? arguments]) async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } on Exception catch (error, stack) {
      // The app rings instead while it is open.
      debugPrint('[minuteurs] $method $error');
      _report?.call(error, stack);
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    final granted = await _call('requestPermission');
    // Android rings from its own service, seen or not: only the message on the lock screen needs a yes.
    return granted || defaultTargetPlatform == TargetPlatform.android;
  }

  @override
  Future<bool> sync(List<TimerAlarm> timers, {required String stop}) => _call('sync', {
    'stop': stop,
    'timers': [
      for (final t in timers) {'id': t.id, 'at': t.at.millisecondsSinceEpoch, 'title': t.title, 'body': t.body},
    ],
  });
}

final timerAlarmsProvider = Provider<TimerAlarms>(
  (ref) => DeviceTimerAlarms((error, stack) => ref.read(crashReporterProvider).record(error, stack)),
);
