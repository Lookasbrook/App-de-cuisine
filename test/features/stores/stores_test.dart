import 'package:app_cuisine/core/lang.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/lists/domain/shopping_item.dart';
import 'package:app_cuisine/features/stores/data/location.dart';
import 'package:app_cuisine/features/stores/domain/store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const shops = [
  Store(
    id: '1',
    name: 'Metro',
    kind: StoreKind.supermarket,
    place: (lat: 45.55, lng: -73.58),
    address: '12 Rue Ontario Est',
  ),
  Store(id: '2', name: 'IGA', kind: StoreKind.supermarket, place: (lat: 45.524, lng: -73.581)),
  Store(id: '3', name: 'Marché Africain', kind: StoreKind.grocery, place: (lat: 45.53, lng: -73.58), world: true),
];

/// Where to buy what is missing. The position is optional, asked only on a tap, and never needed.
void main() {
  test('distances et arrondi', () {
    expect(rounded((lat: 45.523456, lng: -73.581234)), (lat: 45.52, lng: -73.58));
    expect(metresBetween((lat: 45, lng: -73), (lat: 46, lng: -73)), closeTo(111195, 50));
    expect(formatDistance(30, Lang.fr), '50\u00A0m');
    expect(formatDistance(980, Lang.fr), '1,0\u00A0km');
    expect(formatDistance(1240, Lang.en), '1.2\u00A0km');
    expect(formatDistance(14200, Lang.fr), '14\u00A0km');
    expect(Store.fromMap({'nom': 'X'}), isNull);
  });

  testWidgets('demande la position au toucher seulement, puis trie par distance', (tester) async {
    final (location, stores, maps, analytics) = (FakeLocation(), FakeStores(shops), FakeMaps(), FakeAnalytics());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        location: location,
        stores: stores,
        maps: maps,
        analytics: analytics,
        lists: FakeLists(shopping: {'soumbala': const ShoppingItem(), 'tomate': const ShoppingItem()}),
      ),
    );
    await open(tester, '/courses');
    await tapText(tester, 'Où l’acheter');
    expect(find.text('Les magasins près de toi'), findsOneWidget);
    expect(location.asked, 0, reason: 'rien n’est demandé sans un geste');
    expect(stores.asked, isEmpty);

    await tapText(tester, 'Utiliser ma position');
    expect(location.asked, 1);
    expect(find.textContaining('Pour tomate'), findsOneWidget);
    expect(find.text('Épiceries du monde'), findsOneWidget);
    expect(tester.getTopLeft(find.text('IGA')).dy, lessThan(tester.getTopLeft(find.text('Metro')).dy));
    await tester.tap(find.text('Itinéraire').first);
    await tester.pumpAndSettle();
    expect(maps.opened, hasLength(1));
    expect(find.textContaining('OpenStreetMap'), findsOneWidget);
    expect(analytics.events, containsAll(['magasins_vus', 'position_demandee', 'magasins_trouves', 'plans_ouvert']));
  });

  testWidgets('refus : la recherche sur la carte marche sans position', (tester) async {
    final (location, stores, maps) = (FakeLocation(answer: LocationAccess.ask), FakeStores(shops), FakeMaps());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        location: location,
        stores: stores,
        maps: maps,
      ),
    );
    await open(tester, '/ou-acheter?articles=tomate');
    await tapText(tester, 'Utiliser ma position');
    expect(find.text('Pas de souci'), findsOneWidget);
    expect(stores.asked, isEmpty);
    await tapText(tester, 'Chercher sur la carte');
    expect(maps.opened, ['cherche supermarché']);
  });

  testWidgets('position bloquée : réglages ; panne puis nouvel essai ; aucun magasin', (tester) async {
    final (location, stores) = (FakeLocation(now: LocationAccess.blocked), FakeStores());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        location: location,
        stores: stores,
      ),
    );
    await open(tester, '/ou-acheter');
    await tapText(tester, 'Ouvrir les réglages');
    expect(location.settings, 1);
    expect(location.asked, 0);

    // Allowed in the settings, but the phone cannot find itself: coming back retries.
    location
      ..now = LocationAccess.granted
      ..fails = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('ne trouve pas sa position'), findsOneWidget);
    location.fails = false;
    await tapText(tester, 'Réessayer');
    expect(find.textContaining('Aucun magasin connu'), findsOneWidget);
  });

  testWidgets('ce qui va se perdre est proposé au rachat, ajouté seulement au toucher', (tester) async {
    final lists = FakeLists();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        lists: lists,
        kitchen: FakeKitchen(
          articles: {'tomate': const PantryItem(zone: Zone.fridge, peremption: '2000-01-01')},
        ),
      ),
    );
    await open(tester, '/courses');
    expect(find.text('À racheter bientôt'), findsOneWidget);
    expect(lists.shopping, isEmpty);
    await tapText(tester, 'Ajouter');
    expect(lists.shopping.keys, ['tomate']);
    expect(find.text('À racheter bientôt'), findsNothing);
  });
}
