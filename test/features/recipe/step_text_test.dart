import 'dart:convert';
import 'dart:io';

import 'package:app_cuisine/core/lang.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:app_cuisine/features/recipe/domain/step_text.dart';
import 'package:app_cuisine/features/ressource/recipe_editor/domain/recipe_checks.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  test('les quantités écrites dans une étape suivent les portions, comme sur le serveur', () {
    final cases = jsonDecode(File('test/shared/step_amounts.json').readAsStringSync()) as List;
    for (final c in cases.cast<Map<String, dynamic>>()) {
      final lang = c['lang'] == 'en' ? Lang.en : Lang.fr;
      expect(scaleStep(c['text'] as String, (c['factor'] as num).toDouble(), lang), c['expected']);
    }
  });

  test('à voix haute, les abréviations deviennent des mots', () {
    expect(spokenStep('Ajoute 2 c. à soupe, cuis à 74 °C.', Lang.fr), 'Ajoute 2 cuillères à soupe, cuis à 74 degrés.');
  });

  test('chaque fiche de départ se lit en anglais, avec un titre, une astuce et rien à revoir', () {
    for (final r in seedRecipes()) {
      expect(r.inEnglish, isTrue, reason: r.id);
      expect(r.titreEn, isNotNull, reason: r.id);
      expect((r.astuce, r.astuceEn), isNot((null, null)), reason: r.id);
      expect(publishAdvice(r), isEmpty, reason: r.id);
    }
  });

  test('ce qu’une fiche contient survit à un enregistrement', () {
    final recipe = seedRecipes().first;
    final again = Recipe.fromMap(recipe.id, recipe.contentToMap());
    expect(again.contentToMap(), recipe.contentToMap());
    expect(again.titreEn, recipe.titreEn);
    expect(again.photo, isNotNull);
    expect(again.etapes.first.texteEn, isNotNull);
  });

  test('avant de publier : minuteurs trop longs et viande sans repère de cuisson', () {
    const recipe = Recipe(
      id: 'r',
      titre: 'Poulet',
      cuisineId: 'c',
      temps: 20,
      ingredients: [RecipeIngredient(ingredientId: 'poulet_cuisses', quantite: 4, unite: Unit.piece)],
      etapes: [RecipeStep('Cuis le poulet.', minuteur: 1800)],
    );
    expect(publishAdvice(recipe), hasLength(2));
    Recipe step(String text) => Recipe(
      id: 'r',
      titre: 'Poulet',
      cuisineId: 'c',
      temps: 60,
      ingredients: recipe.ingredients,
      etapes: [RecipeStep(text)],
    );
    expect(publishAdvice(step('Au four à 190 °C (375 °F).')), hasLength(1), reason: 'le four ne dit rien du centre');
    expect(publishAdvice(step('Jusqu’à 74 °C au centre.')), isEmpty);
    expect(publishAdvice(step('Jusqu’à 165 °F au centre.')), isEmpty);
  });

  test('dit à voix haute : une cuillère, deux cuillères, et les degrés Fahrenheit', () {
    expect(
      spokenStep('Ajoute 1 c. à thé, puis ½ c. à soupe, à 375 °F.', Lang.fr),
      'Ajoute 1 cuillère à thé, puis ½ cuillère à soupe, à 375 degrés Fahrenheit.',
    );
    expect(spokenStep('Add 1 tbsp, then 1 ½ tsp.', Lang.en), 'Add 1 tablespoon, then 1 ½ teaspoons.');
  });

  test('une étape sans anglais garde les règles du français', () {
    expect(const RecipeStep('Verse 1 litre d’eau.').textIn(Lang.en, 1.5), 'Verse 1,5 litre d’eau.');
    expect(
      (formatTimer(30), formatTimer(90), formatTimer(600), formatTimer(3600)),
      ('30 s', '1 min 30', '10 min', '1 h'),
    );
  });
}
