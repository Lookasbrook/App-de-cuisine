import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/json.dart';
import '../../../core/lang.dart';

typedef Position = ({double lat, double lng});

enum StoreKind {
  supermarket('supermarche', 'Supermarché', 'Supermarket'),
  grocery('epicerie', 'Épicerie', 'Grocery'),
  butcher('boucherie', 'Boucherie', 'Butcher'),
  fishmonger('poissonnerie', 'Poissonnerie', 'Fishmonger'),
  greengrocer('primeur', 'Fruits et légumes', 'Fruit and vegetables');

  const StoreKind(this.id, this._fr, this._en);

  final String id;
  final String _fr;
  final String _en;

  String labelIn(Lang lang) => lang.t(_fr, _en);
}

@immutable
class Store {
  const Store({
    required this.id,
    required this.name,
    required this.kind,
    required this.place,
    this.world = false,
    this.address,
  });

  final String id;
  final String name;
  final StoreKind kind;
  final Position place;

  /// Sells products from elsewhere, as far as its name says.
  final bool world;
  final String? address;

  /// Null when the server sent something unreadable: one bad shop never hides the others.
  static Store? fromMap(Map<String, dynamic> map) {
    final (lat, lng, name) = (map['lat'], map['lng'], readString(map['nom']));
    if (lat is! num || lng is! num || name.isEmpty) return null;
    return Store(
      id: readString(map['id']),
      name: name,
      kind: StoreKind.values.where((k) => k.id == map['type']).firstOrNull ?? StoreKind.grocery,
      place: (lat: lat.toDouble(), lng: lng.toDouble()),
      world: map['monde'] == true,
      address: map['adresse'] is String ? map['adresse'] as String : null,
    );
  }
}

/// About one kilometre: what leaves the phone.
Position rounded(Position p) => (lat: (p.lat * 100).round() / 100, lng: (p.lng * 100).round() / 100);

/// Metres as the crow flies, worked out on the phone with the exact position.
double metresBetween(Position a, Position b) {
  double rad(double degrees) => degrees * math.pi / 180;
  final h =
      math.pow(math.sin(rad(b.lat - a.lat) / 2), 2) +
      math.cos(rad(a.lat)) * math.cos(rad(b.lat)) * math.pow(math.sin(rad(b.lng - a.lng) / 2), 2);
  return 2 * 6371000 * math.asin(math.sqrt(h.clamp(0, 1)));
}

/// « 350 m », « 1,2 km », « 14 km ».
String formatDistance(double metres, Lang lang) {
  if (metres < 975) return '${math.max(50, (metres / 50).round() * 50)}\u00A0m';
  final km = metres / 1000;
  final text = km < 9.95 ? km.toStringAsFixed(1) : km.round().toString();
  return '${lang == Lang.fr ? text.replaceAll('.', ',') : text}\u00A0km';
}
