import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Someone who has just come in: their first name, kept from the first question of the account creation until their
/// profile is saved. Null when nobody came in since the app was opened.
class Arrival extends Notifier<String?> {
  @override
  String? build() => null;

  /// Set before the account exists: the guard moves on as soon as it does.
  void expect(String name) => state = name.trim();

  void forget() => state = null;
}

final arrivalProvider = NotifierProvider<Arrival, String?>(Arrival.new);
