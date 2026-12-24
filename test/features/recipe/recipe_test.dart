import 'dart:convert';
import 'dart:io';

import 'package:app_cuisine/core/lang.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/recipe/domain/rating.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, dynamic>> seed(String name) =>
    (jsonDecode(File('seed/$name.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();

void main() {
  test('les données de départ se lisent sans perte', () {
    for (final map in seed('recettes')) {
      final recipe = Recipe.fromMap(map['id'] as String, map);
      expect(recipe.validee, isTrue);
      final content = recipe.contentToMap();
      for (final key in content.keys) {
        expect(content[key], map[key], reason: '${recipe.id}.$key');
      }
    }
    expect({for (final i in seed('ingredients')) Ingredient.fromMap(i['id'] as String, i).id}, hasLength(168));
    // Every ingredient has an English name (shown when the person chose English).
    final noEnglish = [
      for (final i in seed('ingredients'))
        if (Ingredient.fromMap(i['id'] as String, i).nomEn == null) i['id'],
    ];
    expect(noEnglish, isEmpty);
  });

  test('description : dans la langue lue, en français à défaut, absente sans planter', () {
    const both = Recipe(id: 'r', titre: 'R', cuisineId: 'q', description: 'Doux.', descriptionEn: 'Mellow.');
    expect((both.descriptionIn(Lang.fr), both.descriptionIn(Lang.en)), ('Doux.', 'Mellow.'));
    const frenchOnly = Recipe(id: 'r', titre: 'R', titreEn: 'R', cuisineId: 'q', description: 'Doux.');
    expect(frenchOnly.descriptionIn(Lang.en), 'Doux.');
    expect(frenchOnly.inEnglish, isFalse);
    final none = Recipe.fromMap('r', {'titre': 'R', 'description': '  ', 'description_en': 3});
    expect(none.descriptionIn(Lang.fr), isNull);
    expect(none.contentToMap().keys, isNot(contains('description')));
    for (final map in seed('recettes')) {
      final recipe = Recipe.fromMap(map['id'] as String, map);
      expect(recipe.description, isNotNull, reason: recipe.id);
      expect(recipe.inEnglish, isTrue, reason: recipe.id);
    }
  });

  test('chaque épice dit où l’acheter, dans les deux langues', () {
    final spices = [for (final map in seed('ingredients')) Ingredient.fromMap(map['id'] as String, map)]
        .where((i) => i.zone == Zone.spices);
    expect(spices, isNotEmpty);
    for (final i in spices) {
      expect(i.ouTrouverIn(Lang.fr), isNotNull, reason: i.id);
      expect(i.ouTrouverIn(Lang.en), isNot(i.ouTrouverIn(Lang.fr)), reason: i.id);
    }
    expect(Ingredient.fromMap('x', {'nom': 'X', 'ouTrouver': ''}).ouTrouverIn(Lang.en), isNull);
  });

  test('note moyenne : une décimale, à la façon de chaque langue', () {
    const summary = RatingSummary(count: 12, average: 4.75);
    expect(summary.labelIn(Lang.fr), '★\u00A04,8\u00A0(12)');
    expect(summary.labelIn(Lang.en), '★\u00A04.8\u00A0(12)');
    expect(summary.isEmpty, isFalse);
    expect(RatingSummary.none.isEmpty, isTrue);
  });

  test('quantités lisibles', () {
    expect(formatQuantity(1.25, Unit.piece), '1 ¼');
    expect(formatQuantity(0.1, Unit.piece), '¼');
    expect(formatQuantity(5, Unit.piece), '5');
    expect(formatQuantity(333.3, Unit.gram), '330 g');
    expect(formatQuantity(62.5, Unit.milliliter), '65 ml');
    expect(formatQuantity(0.2, Unit.gram), '1 g');
    expect(formatQuantity(1.5, Unit.tablespoon), '1 ½ c. à soupe');
    expect(formatQuantity(2, Unit.pinch), '2 pincées');
    expect(formatQuantity(1.99, Unit.piece), '2');
    expect(formatQuantity(1000, Unit.gram), '1 kg');
    expect(formatQuantity(1250, Unit.gram), '1,25 kg');
    expect(formatQuantity(1000, Unit.milliliter), '1 L');
    expect(formatQuantity(1500, Unit.milliliter), '1,5 L');
    expect(formatQuantity(995, Unit.gram), '1 kg');
    expect(formatQuantity(990, Unit.gram), '990 g');
  });

  test('durées', () {
    expect(formatMinutes(45), '45 min');
    expect(formatMinutes(120), '2 h');
    expect(formatMinutes(125), '2 h 05');
  });

  test('recherche sans accents, avec synonymes', () {
    const egg = Ingredient(id: 'oeuf', nom: 'Œuf');
    const potato = Ingredient(id: 'pdt', nom: 'Pomme de terre', synonymes: ['patate']);
    expect(egg.matches('oeuf'), isTrue);
    expect(potato.matches(' PATATE '), isTrue);
    expect(potato.matches('riz'), isFalse);
  });

  test('un champ abîmé ne fait pas planter la lecture', () {
    final recipe = Recipe.fromMap('x', {
      'titre': 3,
      'portionsDeBase': 0,
      'ingredients': 'non',
      'etapes': [null],
    });
    expect(recipe.titre, 'Sans titre');
    expect(recipe.portionsDeBase, 1);
    expect(recipe.validee, isFalse);
  });
}
