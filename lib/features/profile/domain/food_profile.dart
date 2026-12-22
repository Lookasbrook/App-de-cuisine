import 'package:flutter/material.dart';

import '../../../core/lang.dart';

/// Health Canada's priority food allergens. Ids are shared with the server and the seed data.
enum Allergen {
  peanuts('arachides', 'Arachides', 'Peanuts', '🥜'),
  treeNuts('fruits_a_coque', 'Noix', 'Tree nuts', '🌰'),
  sesame('sesame', 'Sésame', 'Sesame', '◦'),
  milk('lait', 'Lait', 'Milk', '🥛'),
  eggs('oeufs', 'Œufs', 'Eggs', '🥚'),
  fish('poisson', 'Poisson', 'Fish', '🐟'),
  shellfish('crustaces_mollusques', 'Fruits de mer', 'Shellfish', '🦐'),
  soy('soja', 'Soja', 'Soy', '🫘'),
  wheat('ble', 'Blé (gluten)', 'Wheat (gluten)', '🌾'),
  mustard('moutarde', 'Moutarde', 'Mustard', '🟡'),
  sulphites('sulfites', 'Sulfites', 'Sulphites', '🍇');

  const Allergen(this.id, this.label, this.labelEn, this.emoji);
  final String id;
  final String label;
  final String labelEn;
  final String emoji;

  String labelIn(Lang lang) => lang.t(label, labelEn);

  static Allergen? fromId(Object? id) => values.where((a) => a.id == id).firstOrNull;
}

/// What an ingredient is, for diets. Null: plant-based or dairy/egg.
enum AnimalKind {
  meat('viande'),
  pork('porc'),
  fish('poisson'),
  seafood('fruits_de_mer');

  const AnimalKind(this.id);
  final String id;

  static AnimalKind? fromId(Object? id) => values.where((a) => a.id == id).firstOrNull;
}

enum Diet {
  everything('tout', 'Je mange de tout', 'I eat everything', Icons.restaurant),
  noPork('sans_porc', 'Sans porc', 'No pork', Icons.no_food_outlined),
  pescatarian('pescetarien', 'Pas de viande, poisson oui', 'No meat, fish is fine', Icons.set_meal_outlined),
  vegetarian('vegetarien', 'Végétarien', 'Vegetarian', Icons.eco_outlined);

  const Diet(this.id, this.label, this.labelEn, this.icon);
  final String id;
  final String label;
  final String labelEn;
  final IconData icon;

  String labelIn(Lang lang) => lang.t(label, labelEn);

  static Diet fromId(Object? id) => values.where((d) => d.id == id).firstOrNull ?? Diet.everything;

  bool excludes(AnimalKind? kind) => switch (this) {
    Diet.everything => false,
    Diet.noPork => kind == AnimalKind.pork,
    Diet.pescatarian => kind == AnimalKind.meat || kind == AnimalKind.pork,
    Diet.vegetarian => kind != null,
  };
}

enum CookingLevel {
  beginner('debutant', 'Je débute', 'Just starting'),
  comfortable('aise', 'Je me débrouille', 'I get by'),
  passionate('passionne', 'J’adore cuisiner', 'I love cooking');

  const CookingLevel(this.id, this.label, this.labelEn);
  final String id;
  final String label;
  final String labelEn;

  String labelIn(Lang lang) => lang.t(label, labelEn);

  static CookingLevel? fromId(Object? id) => values.where((l) => l.id == id).firstOrNull;
}

/// What the person wants from their meals. No weight-loss goal: that belongs with a health professional.
enum Goal {
  balanced(
    'equilibre',
    'Bien manger',
    'Eat well',
    'De tout, sans se compliquer la vie.',
    'A bit of everything, no fuss.',
  ),
  muscle(
    'prise_de_masse',
    'Prise de masse',
    'Build muscle',
    'Les plats les plus riches en protéines d’abord.',
    'Dishes highest in protein first.',
  );

  const Goal(this.id, this.label, this.labelEn, this.line, this.lineEn);
  final String id;
  final String label;
  final String labelEn;
  final String line;
  final String lineEn;

  String labelIn(Lang lang) => lang.t(label, labelEn);
  String lineIn(Lang lang) => lang.t(line, lineEn);

  static Goal fromId(Object? id) => values.where((g) => g.id == id).firstOrNull ?? Goal.balanced;
}

/// What Ribo knows about how this person eats. Stored in users/{uid}.preferences.
@immutable
class FoodProfile {
  const FoodProfile({
    this.allergies = const {},
    this.diet = Diet.everything,
    this.cuisines = const {},
    this.excluded = const {},
    this.goal = Goal.balanced,
    this.household = 2,
    this.level,
    this.reminder,
    this.expiryAlerts = true,
    this.completed = false,
  });

  final Set<Allergen> allergies;
  final Diet diet;

  /// Ids of ingredients the person does not eat, for any other reason: treated like an allergy.
  final Set<String> excluded;
  final Goal goal;

  /// Favourite cuisines, shown first.
  final Set<String> cuisines;
  final int household;
  final CookingLevel? level;

  /// Daily « what are we eating today? » reminder; null when the person said no.
  final TimeOfDay? reminder;

  /// Warn the day before something in the kitchen goes off.
  final bool expiryAlerts;
  final bool completed;

  FoodProfile copyWith({
    Set<Allergen>? allergies,
    Diet? diet,
    Set<String>? cuisines,
    Set<String>? excluded,
    Goal? goal,
    int? household,
    CookingLevel? level,
    TimeOfDay? Function()? reminder,
    bool? expiryAlerts,
    bool? completed,
  }) => FoodProfile(
    allergies: allergies ?? this.allergies,
    diet: diet ?? this.diet,
    cuisines: cuisines ?? this.cuisines,
    excluded: excluded ?? this.excluded,
    goal: goal ?? this.goal,
    household: household ?? this.household,
    level: level ?? this.level,
    reminder: reminder != null ? reminder() : this.reminder,
    expiryAlerts: expiryAlerts ?? this.expiryAlerts,
    completed: completed ?? this.completed,
  );

  /// Has an allergy or a diet, both read from an ingredient's tags ([excluded] only needs its id).
  bool get restricted => allergies.isNotEmpty || diet != Diet.everything;

  Map<String, Object?> toMap() => {
    'allergies': [for (final a in allergies) a.id],
    'regime': diet.id,
    'cuisines': cuisines.toList(),
    'exclus': excluded.toList(),
    'objectif': goal.id,
    'foyer': household,
    'niveau': level?.id,
    'rappel': reminder == null ? null : reminder!.hour * 60 + reminder!.minute,
    'alertesPeremption': expiryAlerts,
    'complet': completed,
  };

  factory FoodProfile.fromMap(Object? value) {
    if (value is! Map) return const FoodProfile();
    final allergies = value['allergies'];
    final cuisines = value['cuisines'];
    final excluded = value['exclus'];
    final minutes = value['rappel'];
    final household = value['foyer'];
    return FoodProfile(
      allergies: {if (allergies is List) ...allergies.map(Allergen.fromId).nonNulls},
      diet: Diet.fromId(value['regime']),
      cuisines: {if (cuisines is List) ...cuisines.whereType<String>()},
      excluded: {if (excluded is List) ...excluded.whereType<String>()},
      goal: Goal.fromId(value['objectif']),
      household: household is num ? household.toInt().clamp(1, 12) : 2,
      level: CookingLevel.fromId(value['niveau']),
      reminder: minutes is num ? TimeOfDay(hour: minutes ~/ 60 % 24, minute: minutes.toInt() % 60) : null,
      expiryAlerts: value['alertesPeremption'] != false,
      completed: value['complet'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FoodProfile &&
      _sameSet(other.allergies, allergies) &&
      other.diet == diet &&
      _sameSet(other.cuisines, cuisines) &&
      _sameSet(other.excluded, excluded) &&
      other.goal == goal &&
      other.household == household &&
      other.level == level &&
      other.reminder == reminder &&
      other.expiryAlerts == expiryAlerts &&
      other.completed == completed;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(allergies),
    diet,
    Object.hashAllUnordered(cuisines),
    Object.hashAllUnordered(excluded),
    goal,
    household,
    level,
    reminder,
    expiryAlerts,
    completed,
  );
}

bool _sameSet<T>(Set<T> a, Set<T> b) => a.length == b.length && a.containsAll(b);
