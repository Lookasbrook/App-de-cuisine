import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('un article va dans la zone de repli si la sienne n’existe pas', () {
    const kitchen = Kitchen(
      config: KitchenConfig(zones: {Zone.fridge, Zone.pantry}),
      articles: {
        'crevettes': PantryItem(zone: Zone.freezer),
        'sel': PantryItem(zone: Zone.spices),
        'lait': PantryItem(zone: Zone.fridge),
      },
    );
    expect(kitchen.inZone(Zone.fridge).keys, {'crevettes', 'lait'});
    expect(kitchen.inZone(Zone.pantry).keys, {'sel'});
  });

  test('un article périmé hier n’est plus disponible ; aujourd’hui, si', () {
    const kitchen = Kitchen(
      articles: {
        'a': PantryItem(zone: Zone.fridge, peremption: '2026-12-20'),
        'b': PantryItem(zone: Zone.fridge, peremption: '2026-12-21'),
        'c': PantryItem(zone: Zone.fridge),
      },
    );
    expect(kitchen.available(DateTime(2026, 12, 21, 23)), {'b', 'c'});
  });

  test('la configuration survit à un aller-retour', () {
    const config = KitchenConfig(
      typeCuisine: 'ilot',
      zones: {Zone.fridge, Zone.pantry, Zone.spices},
      equipement: ['four', 'perso_wok'],
      appareilsPerso: [
        Appliance(id: 'perso_wok', nom: 'Wok', fonctions: ['cuire_plaque']),
      ],
    );
    final copy = KitchenConfig.fromMap(config.toMap());
    expect(copy.toMap(), config.toMap());
    expect(copy.zones, config.zones);
  });
}
