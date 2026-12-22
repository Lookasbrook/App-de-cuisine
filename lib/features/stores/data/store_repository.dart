import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import '../../../core/json.dart';
import '../domain/store.dart';

abstract interface class StoreRepository {
  Future<List<Store>> near(Position position);
}

class FunctionsStoreRepository implements StoreRepository {
  @override
  Future<List<Store>> near(Position position) async {
    final place = rounded(position);
    final result = await appFunctions.httpsCallable('trouverMagasins').call<Object?>({
      'lat': place.lat,
      'lng': place.lng,
    });
    final data = Map<String, dynamic>.from(result.data! as Map);
    return [for (final m in readMaps(data['magasins'])) ?Store.fromMap(m)];
  }
}

final storeRepositoryProvider = Provider<StoreRepository>((ref) => FunctionsStoreRepository());

/// The phone's own maps: directions, or a plain search when the position is not shared.
abstract interface class MapsApp {
  Future<bool> directions(Store store);
  Future<bool> search(String words);
}

class ExternalMaps implements MapsApp {
  bool get _apple => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> _open(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

  @override
  Future<bool> directions(Store store) {
    final to = '${store.place.lat},${store.place.lng}';
    return _open(
      _apple
          ? Uri.https('maps.apple.com', '/', {'daddr': to, 'q': store.name})
          : Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': to}),
    );
  }

  @override
  Future<bool> search(String words) => _open(
    _apple
        ? Uri.https('maps.apple.com', '/', {'q': words})
        : Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': words}),
  );
}

final mapsAppProvider = Provider<MapsApp>((ref) => ExternalMaps());
