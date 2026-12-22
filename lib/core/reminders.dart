import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase/crash_reporter.dart';

/// One notification at a given moment, for food that is about to go off.
class ExpiryAlert {
  const ExpiryAlert({required this.id, required this.at, required this.title, required this.body});

  final int id;
  final DateTime at;
  final String title;
  final String body;
}

/// The phone's own notifications, scheduled on the device: nothing goes through a server.
abstract interface class Reminders {
  /// Asks to show notifications (Android 13+, iOS). False when the person refused.
  Future<bool> requestPermission();

  /// Every day at [time]; replaces the previous daily reminder.
  Future<void> scheduleDaily({required TimeOfDay time, required String title, required String body});
  Future<void> cancelDaily();

  /// Replaces every expiry alert with these.
  Future<void> scheduleExpiry(List<ExpiryAlert> alerts);
}

/// Native code in MainActivity.kt (AlarmManager) and AppDelegate.swift (UNUserNotificationCenter).
class DeviceReminders implements Reminders {
  DeviceReminders([this._report]);

  /// Where a scheduling failure goes: a reminder that silently never fires is a bug we want to see.
  final void Function(Object error, StackTrace stack)? _report;

  static const _channel = MethodChannel('ribo/reminders');

  bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    if (!_supported) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error, stack) {
      debugPrint('[rappels] $method ${error.code} ${error.message}');
      _report?.call(error, stack);
      return null;
    } on MissingPluginException catch (error, stack) {
      // The native side is part of the app: missing means a broken build, not an old phone.
      _report?.call(error, stack);
      return null;
    }
  }

  @override
  Future<bool> requestPermission() async => await _call<bool>('requestPermission') ?? false;

  @override
  Future<void> scheduleDaily({required TimeOfDay time, required String title, required String body}) =>
      _call<void>('scheduleDaily', {'hour': time.hour, 'minute': time.minute, 'title': title, 'body': body});

  @override
  Future<void> cancelDaily() => _call<void>('cancelDaily');

  @override
  Future<void> scheduleExpiry(List<ExpiryAlert> alerts) => _call<void>('scheduleExpiry', [
    for (final a in alerts) {'id': a.id, 'at': a.at.millisecondsSinceEpoch, 'title': a.title, 'body': a.body},
  ]);
}

final remindersProvider = Provider<Reminders>(
  (ref) => DeviceReminders((error, stack) => ref.read(crashReporterProvider).record(error, stack)),
);
