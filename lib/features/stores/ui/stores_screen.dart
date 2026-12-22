import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../data/location.dart';
import '../data/store_repository.dart';
import '../domain/store.dart';

/// Where to find what is missing: shops nearby if the person shares their position, the phone's maps otherwise.
class StoresScreen extends ConsumerStatefulWidget {
  const StoresScreen({super.key, this.items = const []});

  /// Ingredients still to buy.
  final List<String> items;

  @override
  ConsumerState<StoresScreen> createState() => _StoresScreenState();
}

class _StoresScreenState extends ConsumerState<StoresScreen> with WidgetsBindingObserver {
  /// Null while we look at what the phone allows.
  LocationAccess? _access;
  bool _refused = false;
  bool _searching = false;
  Object? _error;
  Position? _here;
  List<Store>? _stores;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(analyticsProvider).log('magasins_vus', {'nb': widget.items.length});
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the phone's settings.
    if (state == AppLifecycleState.resumed && _access != LocationAccess.granted && !_searching) _check();
  }

  Future<void> _check() async {
    var access = LocationAccess.ask;
    try {
      access = await ref.read(phoneLocationProvider).access();
    } catch (_) {
      // Unknown: the person can still press the button.
    }
    if (!mounted) return;
    setState(() => _access = access);
    if (access == LocationAccess.granted && _stores == null) await _search();
  }

  Future<void> _share() async {
    if (_searching) return;
    setState(() => _searching = true);
    var access = LocationAccess.ask;
    try {
      access = await ref.read(phoneLocationProvider).request();
    } catch (error) {
      debugPrint('[position] $error');
    }
    if (!mounted) return;
    ref.read(analyticsProvider).log('position_demandee', {'reponse': access.name});
    setState(() {
      _searching = false;
      _access = access;
      _refused = access != LocationAccess.granted;
    });
    if (access == LocationAccess.granted) await _search();
  }

  Future<void> _search() async {
    if (_searching) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    Position here;
    try {
      here = await ref.read(phoneLocationProvider).current();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = const Failure(
          'Ton téléphone ne trouve pas sa position. Réessaie près d’une fenêtre.',
          en: 'Your phone can’t find its position. Try again near a window.',
          reason: 'position',
        );
      });
      return;
    }
    try {
      final stores = await ref.read(storeRepositoryProvider).near(here);
      stores.sort((a, b) => metresBetween(here, a.place).compareTo(metresBetween(here, b.place)));
      if (!mounted) return;
      ref.read(analyticsProvider).log('magasins_trouves', {'nb': stores.length});
      setState(() {
        _here = here;
        _stores = stores;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _maps(Future<bool> Function(MapsApp maps) open) async {
    var opened = false;
    try {
      opened = await open(ref.read(mapsAppProvider));
    } catch (error) {
      debugPrint('[plans] $error');
    }
    if (!opened && mounted) {
      showMessage(context, context.t('Aucune app de cartes sur ce téléphone.', 'No maps app on this phone.'));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.t('Où l’acheter', 'Where to buy'))),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: _body(context)),
      ),
    ),
  );

  Widget _body(BuildContext context) {
    if (_error case final error?) {
      return MessageView(
        icon: Icons.location_off_outlined,
        message: failureText(context, error),
        actions: [
          FilledButton(onPressed: _search, child: Text(context.t('Réessayer', 'Try again'))),
          _searchInMaps(context),
        ],
      );
    }
    if (_searching || _access == null || (_access == LocationAccess.granted && _stores == null)) {
      return const LoadingView();
    }
    return _access == LocationAccess.granted ? _results(context, _stores!) : _ask(context);
  }

  /// What the position is for, before the phone's own question. Saying no changes nothing else in the app.
  Widget _ask(BuildContext context) {
    final theme = Theme.of(context);
    final (title, text) = switch (_access) {
      LocationAccess.blocked => (
        context.t('La position est bloquée', 'Location is blocked'),
        context.t(
          'Autorise-la dans les réglages du téléphone, ou cherche directement sur la carte.',
          'Allow it in your phone’s settings, or search directly on the map.',
        ),
      ),
      LocationAccess.off => (
        context.t('La position est coupée', 'Location is turned off'),
        context.t(
          'Active-la dans les réglages du téléphone, ou cherche directement sur la carte.',
          'Turn it on in your phone’s settings, or search directly on the map.',
        ),
      ),
      _ when _refused => (
        context.t('Pas de souci', 'No problem'),
        context.t(
          'Cherche sur la carte de ton téléphone, sans partager ta position avec l’app.',
          'Search on your phone’s map, without sharing your position with the app.',
        ),
      ),
      _ => (
        context.t('Les magasins près de toi', 'Shops near you'),
        context.t(
          'Avec ta position, l’app montre les épiceries et supermarchés les plus proches. C’est facultatif.',
          'With your position, the app shows the closest groceries and supermarkets. It’s optional.',
        ),
      ),
    };
    final settings = _access == LocationAccess.blocked || _access == LocationAccess.off;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text(title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(text, style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted)),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: settings ? () => ref.read(phoneLocationProvider).openSettings() : _share,
          child: Text(
            settings
                ? context.t('Ouvrir les réglages', 'Open settings')
                : context.t('Utiliser ma position', 'Use my position'),
          ),
        ),
        const SizedBox(height: 10),
        _searchInMaps(context),
        const SizedBox(height: 20),
        Text(
          context.t(
            'Ta position est arrondie à environ 1\u00A0km avant de quitter le téléphone. Elle n’est pas gardée avec ton compte.',
            'Your position is rounded to about 1 km before it leaves the phone. It isn’t kept with your account.',
          ),
          style: theme.textTheme.bodySmall?.copyWith(color: context.palette.muted),
        ),
      ],
    );
  }

  Widget _searchInMaps(BuildContext context) => OutlinedButton(
    onPressed: () {
      ref.read(analyticsProvider).log('plans_ouvert', {'depuis': 'recherche'});
      final names = ref.read(ingredientsByIdProvider).value ?? const <String, Ingredient>{};
      final special = widget.items.any((id) => names[id]?.rayon == Aisle.specialty);
      _maps(
        (maps) => maps.search(
          special ? context.t('épicerie du monde', 'international grocery') : context.t('supermarché', 'supermarket'),
        ),
      );
    },
    child: Text(context.t('Chercher sur la carte', 'Search on the map')),
  );

  Widget _results(BuildContext context, List<Store> stores) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted);
    if (stores.isEmpty) {
      return MessageView(
        icon: Icons.storefront_outlined,
        message: context.t(
          'Aucun magasin connu près d’ici. La carte de ton téléphone en trouvera peut-être.',
          'No known shop around here. Your phone’s map may find one.',
        ),
        actions: [_searchInMaps(context)],
      );
    }
    final names = ref.watch(ingredientsByIdProvider).value ?? const <String, Ingredient>{};
    List<String> wanted(Aisle aisle) => [
      for (final id in widget.items)
        if (names[id] case final i? when i.rayon == aisle) i.nomIn(context.lang).toLowerCase(),
    ];
    final special = wanted(Aisle.specialty);
    final common = wanted(Aisle.supermarket);
    final world = stores.where((s) => s.world).toList();
    final markets = stores.where((s) => !s.world && s.kind == StoreKind.supermarket).toList();
    final others = stores.where((s) => !s.world && s.kind != StoreKind.supermarket).toList();
    // The hard-to-find first, when there is any on the list.
    final groups = [
      (context.t('Épiceries du monde', 'World groceries'), special, world),
      (context.t('Supermarchés', 'Supermarkets'), common, markets),
      (
        context.t('Boucheries, poissonneries et primeurs', 'Butchers, fishmongers, greengrocers'),
        const <String>[],
        others,
      ),
    ];
    if (special.isEmpty) groups.insert(1, groups.removeAt(0));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        for (final (title, items, shops) in groups)
          if (shops.isNotEmpty) ...[
            SectionTitle(title, padding: const EdgeInsets.fromLTRB(0, 16, 0, 2)),
            if (items.isNotEmpty) Text(context.t('Pour ${_some(items)}', 'For ${_some(items)}'), style: muted),
            const SizedBox(height: 4),
            for (final (i, store) in shops.take(6).indexed) ...[
              if (i > 0) const Divider(),
              _StoreRow(
                store: store,
                distance: formatDistance(metresBetween(_here!, store.place), context.lang),
                onDirections: () {
                  ref.read(analyticsProvider).log('plans_ouvert', {'depuis': 'magasin'});
                  _maps((maps) => maps.directions(store));
                },
              ),
            ],
          ],
        const SizedBox(height: 20),
        Text(
          context.t(
            'Le stock n’est pas vérifié\u00A0: pour un produit rare, appelle avant d’y aller. Distances à vol d’oiseau.',
            'Stock isn’t checked: for a rare product, call before you go. Distances as the crow flies.',
          ),
          style: theme.textTheme.bodySmall?.copyWith(color: context.palette.muted),
        ),
        const SizedBox(height: 4),
        Text(
          // Required by the licence of the data.
          context.t('Magasins\u00A0: © contributeurs OpenStreetMap', 'Shops: © OpenStreetMap contributors'),
          style: theme.textTheme.bodySmall?.copyWith(color: context.palette.muted),
        ),
      ],
    );
  }

  String _some(List<String> items) =>
      items.length <= 3 ? items.join(', ') : '${items.take(3).join(', ')} +\u00A0${items.length - 3}';
}

class _StoreRow extends StatelessWidget {
  const _StoreRow({required this.store, required this.distance, required this.onDirections});

  final Store store;
  final String distance;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(store.name),
    subtitle: Text(
      [distance, store.address ?? store.kind.labelIn(context.lang)].join('  ·  '),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
    ),
    trailing: TextButton(
      onPressed: onDirections,
      child: Text(
        context.t('Itinéraire', 'Directions'),
        semanticsLabel: context.t('Itinéraire vers ${store.name}', 'Directions to ${store.name}'),
      ),
    ),
  );
}
