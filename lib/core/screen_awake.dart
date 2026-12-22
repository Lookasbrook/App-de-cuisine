import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen on while cooking: hands are floured, the phone must not go dark mid-step.
abstract interface class ScreenAwake {
  Future<void> keepOn(bool on);
}

class WakelockScreenAwake implements ScreenAwake {
  @override
  Future<void> keepOn(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {
      // A comfort, not a feature: a phone that refuses only means the screen may dim.
    }
  }
}

final screenAwakeProvider = Provider<ScreenAwake>((ref) => WakelockScreenAwake());
