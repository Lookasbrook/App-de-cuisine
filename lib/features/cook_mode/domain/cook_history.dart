import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../core/json.dart';

/// One completed cooking session stored under `users/{uid}/historique/{id}`.
@immutable
class CookHistoryEntry {
  const CookHistoryEntry({
    required this.id,
    required this.recetteId,
    required this.titre,
    required this.cuisineId,
    required this.portions,
    required this.cuisineeLe,
    this.photo,
  });

  final String id;
  final String recetteId;
  final String titre;
  final String cuisineId;
  final String? photo;
  final int portions;
  final DateTime cuisineeLe;

  factory CookHistoryEntry.fromMap(String id, Map<String, dynamic> map) {
    final rawTime = map['cuisineeLe'];
    final date = switch (rawTime) {
      Timestamp() => rawTime.toDate(),
      DateTime() => rawTime,
      String() => DateTime.tryParse(rawTime) ?? DateTime.now(),
      _ => DateTime.now(),
    };
    return CookHistoryEntry(
      id: id,
      recetteId: readString(map['recetteId']),
      titre: readString(map['titre']),
      cuisineId: readString(map['cuisineId']),
      photo: map['photo'] is String ? map['photo'] as String : null,
      portions: readInt(map['portions'], 2),
      cuisineeLe: date,
    );
  }
}
