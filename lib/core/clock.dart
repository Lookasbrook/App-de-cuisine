import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Replaced in tests: timers and expiry dates depend on it.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
