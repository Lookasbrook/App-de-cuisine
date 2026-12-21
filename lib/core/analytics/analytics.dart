import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Event names and parameters are listed in docs/SCREENS.md.
/// Never pass free text or personal data.
abstract interface class Analytics {
  void log(String event, [Map<String, Object> parameters]);
}

class FirebaseAppAnalytics implements Analytics {
  @override
  void log(String event, [Map<String, Object> parameters = const {}]) {
    // Measuring must never break the journey.
    FirebaseAnalytics.instance
        .logEvent(name: event, parameters: parameters.isEmpty ? null : parameters)
        .catchError((Object e) => debugPrint('[analytics] $e'));
  }
}

class LogAnalytics implements Analytics {
  @override
  void log(String event, [Map<String, Object> parameters = const {}]) => debugPrint('[analytics] $event $parameters');
}

final analyticsProvider = Provider<Analytics>((ref) => LogAnalytics());
