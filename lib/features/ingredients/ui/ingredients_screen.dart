import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/json.dart';
import '../../../core/failure.dart';
import '../../../core/navigation.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../../capture/data/photo_repository.dart';
import '../../capture/ui/photo_screen.dart' show logDetection, modeParameter, troubleFailure;
import '../../kitchen/data/kitchen_repository.dart';
import '../../kitchen/domain/kitchen.dart';
import '../../lists/data/lists_repository.dart';
import '../../lists/domain/shopping_item.dart';
import '../data/ingredient_repository.dart';
import '../domain/detection.dart';
import '../domain/ingredient.dart';
import 'ingredient_image.dart';

/// One screen for the checklist and for correcting a photo. Nothing is saved before the button is pressed.
class IngredientsScreen extends ConsumerWidget {
  const IngredientsScreen({super.key, this.zone, this.thenChooseCuisine = false});

  final Zone? zone;
  final bool thenChooseCuisine;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(context.t('Qu’est-ce que tu as ?', 'What do you have?'))),
    body: PageBody(
      child: AsyncView(
        value: ref.watch(ingredientsProvider),
        onRetry: () => ref.invalidate(ingredientsProvider),
        builder: (all) => AsyncView(
          value: ref.watch(kitchenProvider),
          onRetry: ref.retryKitchen,
          builder: (kitchen) => all.isEmpty
              ? MessageView(
                  icon: Icons.list_alt,
                  message: context.t(
                    'La liste des ingrédients est vide pour l’instant.',
                    'The ingredient list is empty for now.',
                  ),
                )
              : _Checklist(all: all, kitchen: kitchen, zone: zone, thenChooseCuisine: thenChooseCuisine),
        ),
      ),
    ),
  );
}

class _Checklist extends ConsumerStatefulWidget {
  const _Checklist({required this.all, required this.kitchen, required this.zone, required this.thenChooseCuisine});

  final List<Ingredient> all;
  final Kitchen kitchen;
  final Zone? zone;
  final bool thenChooseCuisine;

  @override
  ConsumerState<_Checklist> createState() => _ChecklistState();
}

class _ChecklistState extends ConsumerState<_Checklist> {
  late Detection? _detection = ref.read(detectionProvider);
  late final Set<String> _initial = widget.kitchen.articles.keys.toSet();
  late final Set<String> _checked = {..._initial, ...?_detection?.ingredientIds};
  late Zone? _zone = widget.zone;
  String _query = '';
  final _search = TextEditingController();

  /// Unticked by hand: another photo of the same shelf must not tick it again.
  final _refused = <String>{};
  bool _busy = false;

  /// How many new foods the last extra photo showed.
  int? _more;

  /// Reading one more photo.
  bool _looking = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Set<String> get _added => _checked.difference(_initial);

  /// Unticking a line of a receipt says « I did not buy it », not « I no longer have the one at home ».
  Set<String> get _removed => {
    for (final id in _initial.difference(_checked))
      if (!_receipt || !(_detection!.ingredientIds.contains(id) || _detection!.unsure.contains(id))) id,
  };

  PhotoScanMode get _mode => _detection?.mode ?? PhotoScanMode.food;
  bool get _receipt => _mode == PhotoScanMode.receipt;

  /// The person's choice: what the receipt shows also leaves the shopping list.
  bool _clearList = true;

  /// Bought for sure: read clearly on the receipt or ticked by hand, and still ticked. A food already in the kitchen
  /// that the AI only guessed is not one of them.
  Set<String> get _bought =>
      _receipt ? {...?_detection?.ingredientIds, ..._added}.intersection(_checked) : const <String>{};

  /// Bought again while the one in the kitchen has expired: the new one replaces it, as from the shopping list.
  Set<String> get _renewed {
    final today = ref.read(clockProvider)();
    return {
      for (final id in _bought.intersection(_initial))
        if (widget.kitchen.articles[id]?.isExpired(today) ?? false) id,
    };
  }

  /// Bought and on the shopping list, whatever the person chose to do with it.
  Set<String> _listed(Map<String, ShoppingItem>? shopping) => _bought.intersection({...?shopping?.keys});

  /// Says what the button will do, the shopping list included when nothing else changes.
  String _buttonLabel({required int added, required int removed, required bool clears}) {
    if (added == 0 && removed == 0) {
      return clears ? context.t('Mettre ma liste à jour', 'Update my list') : context.t('Continuer', 'Continue');
    }
    return [
      if (added > 0) context.t('Ajouter $added', 'Add $added'),
      if (removed > 0)
        added > 0 ? context.t('retirer $removed', 'remove $removed') : context.t('Retirer $removed', 'Remove $removed'),
    ].join(context.t(' et ', ' and '));
  }

  /// The fridge, then the pantry: each photo adds to the last, and corrections already made stay.
  Future<void> _addPhoto() async {
    if (_looking || _busy) return;
    final analytics = ref.read(analyticsProvider);
    final photos = ref.read(photoRepositoryProvider);
    setState(() {
      _looking = true;
      _error = null;
    });
    try {
      final photo = await photos.pick(camera: true, mode: _mode);
      if (photo == null || !mounted) return;
      analytics.log('photo_prise', {'source': 'appareil', 'ajout': 1, ...modeParameter(_mode)});
      final more = await photos.analyse(photo, mode: _mode);
      logDetection(analytics, more);
      if (!mounted) return;
      if (more.isEmpty && more.trouble != null) throw troubleFailure(more.trouble!, _mode);
      final before = {...?_detection?.ingredientIds, ...?_detection?.unsure};
      final found = {...more.ingredientIds, ...more.unsure}.difference(before).length;
      setState(() {
        _detection = _detection?.plus(more) ?? more;
        _checked.addAll(more.ingredientIds.where((id) => !_refused.contains(id)));
        // Nothing gets ticked out of sight.
        _zone = null;
        _query = '';
        _search.clear();
        _more = found;
      });
      ref.read(detectionProvider.notifier).set(_detection);
    } catch (error) {
      analytics.log('photo_echouee', {'raison': Failure.from(error).reason, ...modeParameter(_mode)});
      if (mounted) setState(() => _error = failureText(context, error));
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final byId = {for (final i in widget.all) i.id: i};
    final zones = widget.kitchen.zones;
    // Read before the first wait: the person may leave the screen meanwhile.
    final analytics = ref.read(analyticsProvider);
    final detection = ref.read(detectionProvider.notifier);
    final uid = ref.read(currentUidProvider);
    final lists = ref.read(listsRepositoryProvider);
    final stocked = widget.kitchen.articles;
    final (added, removed, renewed, bought) = (_added, _removed, _renewed, _bought);
    final cleared = _receipt && _clearList ? _listed(ref.read(shoppingProvider).value) : const <String>{};
    try {
      if (added.isNotEmpty || removed.isNotEmpty || renewed.isNotEmpty) {
        await ref
            .read(kitchenRepositoryProvider)
            .updateArticles(
              uid,
              set: {
                for (final id in added)
                  if (byId[id] case final ingredient?) id: PantryItem(zone: ingredient.zone.within(zones)),
                for (final id in renewed) id: PantryItem(zone: stocked[id]!.zone),
              },
              remove: removed,
            );
      }
      // The kitchen first: if this fails, nothing bought is lost, and pressing again finishes the job.
      if (cleared.isNotEmpty) await lists.updateShopping(uid, remove: cleared);
      final seen = _detection?.ingredientIds.toSet();
      final corrected = seen == null ? 0 : seen.difference(_checked).length + added.difference(seen).length;
      if (_receipt) {
        analytics.log('facture_confirmee', {
          'nb': bought.length,
          'ajoutes': added.length + renewed.length,
          'corriges': corrected,
          'courses': cleared.length,
        });
      } else {
        analytics.log('ingredients_confirmes', {
          'nb': _checked.length,
          'source': seen == null ? 'liste' : 'photo',
          if (seen != null) 'corriges': corrected,
        });
      }
      detection.set(null);
      if (mounted) context.goFromHome(widget.thenChooseCuisine ? '/cuisines' : '/ma-cuisine');
    } catch (error) {
      if (mounted) setState(() => _error = failureText(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unsure = _detection?.unsure.toSet() ?? const <String>{};
    final seen = {...?_detection?.ingredientIds, ...unsure};
    final visible = widget.all.where((i) => i.matches(_query) && (_zone == null || i.zone == _zone)).toList();
    // The catalog comes sorted by its French name; in English, sort by what the person reads.
    if (context.lang == Lang.en) visible.sort((a, b) => fold(a.nomIn(Lang.en)).compareTo(fold(b.nomIn(Lang.en))));
    // Grouped by zone while browsing everything; a flat list once the user searches or filters.
    final grouped = _zone == null && _query.trim().isEmpty;
    final listed = _receipt ? _listed(ref.watch(shoppingProvider).value) : const <String>{};
    final renewed = _renewed;
    final rows = <Widget>[
      if (_detection != null) _photoSummary(context, seen),
      if (listed.isNotEmpty) _shoppingToggle(context, listed),
      for (final i in visible)
        if (seen.contains(i.id) && !unsure.contains(i.id))
          _tile(
            i,
            subtitle: _receipt
                ? _receiptLine(context, i, renewed: renewed.contains(i.id))
                : context.t('Vu sur la photo', 'Seen in the photo'),
          ),
      for (final i in visible)
        if (unsure.contains(i.id))
          _tile(i, subtitle: context.t('À vérifier : l’IA hésite', 'To check: the AI isn’t sure')),
      if (grouped)
        for (final zone in Zone.values) ...[
          if (visible.any((i) => i.zone == zone && !seen.contains(i.id))) _zoneHeader(zone, visible),
          for (final i in visible)
            if (i.zone == zone && !seen.contains(i.id)) _tile(i),
        ]
      else
        for (final i in visible)
          if (!seen.contains(i.id)) _tile(i),
    ];
    final (added, removed) = (_added.length + renewed.length, _removed.length);
    final clears = _clearList && listed.isNotEmpty;
    final unchanged = added + removed == 0 && !clears;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              labelText: context.t('Chercher', 'Search'),
              prefixIcon: const Icon(Icons.search),
            ),
            textInputAction: TextInputAction.search,
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        SizedBox(
          // At least 48 to the finger, taller with a large text size.
          height: 32 + MediaQuery.textScalerOf(context).scale(17),
          child: ShaderMask(
            // Fades the right edge: shows that the row scrolls.
            shaderCallback: (rect) => const LinearGradient(
              colors: [Colors.black, Colors.black, Colors.transparent],
              stops: [0, 0.88, 1],
            ).createShader(rect),
            blendMode: BlendMode.dstIn,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 32, 0),
              children: [
                for (final zone in [null, ...Zone.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      showCheckmark: false,
                      avatar: zone == null ? null : Icon(zone.icon, size: 18, color: zone.inkOf(context)),
                      label: Text(zone?.labelIn(context.lang) ?? context.t('Tout', 'All')),
                      selected: _zone == zone,
                      onSelected: (_) => setState(() => _zone = zone),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: visible.isEmpty
              ? MessageView(
                  icon: Icons.search_off,
                  message: context.t(
                    'Aucun ingrédient ne correspond. Il n’est peut-être pas encore dans la liste.',
                    'No ingredient matches. It may not be on the list yet.',
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: rows.length,
                  itemBuilder: (_, index) => rows[index],
                ),
        ),
        BottomAction(
          above: _error != null
              ? Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
                )
              : Text(
                  context.t(
                    '${_checked.length} coché${_checked.length > 1 ? 's' : ''}'
                        '${unchanged ? ', rien de changé' : ''}',
                    '${_checked.length} checked${unchanged ? ', nothing changed' : ''}',
                  ),
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
          child: FilledButton(
            onPressed: _busy || _looking ? null : _confirm,
            child: _busy
                ? SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: context.palette.onLeaf),
                  )
                : Text(_buttonLabel(added: added, removed: removed, clears: clears)),
          ),
        ),
      ],
    );
  }

  Widget _zoneHeader(Zone zone, List<Ingredient> visible) {
    final checked = visible.where((i) => i.zone == zone && _checked.contains(i.id)).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Row(
        spacing: 10,
        children: [
          LeadIcon(icon: zone.icon, color: zone.inkOf(context)),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(zone.labelIn(context.lang), style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
          if (checked > 0) MetaPill(icon: Icons.check, label: '$checked', tone: PillTone.good),
        ],
      ),
    );
  }

  /// « Lu sur la facture · Frigo »: where it goes, or where it already is.
  String _receiptLine(BuildContext context, Ingredient ingredient, {required bool renewed}) {
    final stocked = _initial.contains(ingredient.id);
    final zone = (stocked ? widget.kitchen.articles[ingredient.id]?.zone : null) ?? ingredient.zone;
    return [
      context.t('Lu sur la facture', 'Read on the receipt'),
      zone.within(widget.kitchen.zones).labelIn(context.lang),
      if (renewed)
        context.t('remplace celui qui est périmé', 'replaces the expired one')
      else if (stocked)
        context.t('déjà dans ta cuisine', 'already in your kitchen'),
    ].join(' · ');
  }

  /// In the list rather than above the button: at 200 % text size it would push the foods off the screen.
  Widget _shoppingToggle(BuildContext context, Set<String> listed) => SwitchListTile(
    value: _clearList,
    onChanged: _busy ? null : (value) => setState(() => _clearList = value),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    title: Text(context.t('Retirer aussi de ma liste de courses', 'Also remove from my shopping list')),
    subtitle: Text(
      [
        for (final i in widget.all)
          if (listed.contains(i.id)) i.nomIn(context.lang),
      ].join(', '),
    ),
  );

  Widget _photoSummary(BuildContext context, Set<String> seen) => Container(
    margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: context.palette.leafSoft, borderRadius: BorderRadius.circular(14)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(_receipt ? Icons.receipt_long_outlined : Icons.photo_camera_outlined, color: context.palette.leafDeep),
            Expanded(
              child: Text(
                (_detection?.demo ?? false)
                    ? _receipt
                          ? context.t(
                              'Mode démonstration : ces aliments sont un exemple, ils ne viennent pas de ta facture. Décoche ce que tu n’as pas.',
                              'Demo mode: these foods are an example, they don’t come from your receipt. Uncheck what you don’t have.',
                            )
                          : context.t(
                              'Mode démonstration : ces aliments sont un exemple, ils ne viennent pas de ta photo. Décoche ce que tu n’as pas.',
                              'Demo mode: these foods are an example, they don’t come from your photo. Uncheck what you don’t have.',
                            )
                    : seen.isEmpty
                    ? _receipt
                          ? context.t(
                              'Aucun aliment reconnu sur la facture. Coche ce que tu as acheté.',
                              'No food recognised on the receipt. Check what you bought.',
                            )
                          : context.t(
                              'Aucun aliment reconnu sur la photo. Coche ce que tu as.',
                              'No food recognised in the photo. Check what you have.',
                            )
                    : (_detection?.ingredientIds.isEmpty ?? true)
                    ? context.t(
                        'L’IA hésite sur ces aliments. Coche ceux que tu as.',
                        'The AI isn’t sure about these foods. Check the ones you have.',
                      )
                    : _receipt
                    ? context.t(
                        'Voici ce que l’IA a lu sur ta facture. Décoche ce qui est faux, coche ce qui manque.',
                        'Here’s what the AI read on your receipt. Uncheck what’s wrong, check what’s missing.',
                      )
                    : context.t(
                        'Voici ce que l’IA a reconnu. Décoche ce qui est faux, coche ce qui manque.',
                        'Here’s what the AI spotted. Uncheck what’s wrong, check what’s missing.',
                      ),
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: context.palette.leafDeep, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
        // Written here: a message at the bottom would cover the button.
        if (_more case final found?)
          Semantics(
            liveRegion: true,
            child: Text(
              found == 0
                  ? context.t('Rien de nouveau sur cette photo.', 'Nothing new in this photo.')
                  : context.t(
                      '$found aliment${found > 1 ? 's' : ''} de plus sur cette photo.',
                      '$found more food${found > 1 ? 's' : ''} in this photo.',
                    ),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.leafDeep),
            ),
          ),
        TextButton.icon(
          onPressed: _looking || _busy ? null : _addPhoto,
          icon: _looking
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.add_a_photo_outlined),
          label: Text(
            _looking
                ? context.t('Analyse de la photo…', 'Analysing the photo…')
                : context.t('Ajouter une autre photo', 'Add another photo'),
          ),
        ),
      ],
    ),
  );

  Widget _tile(Ingredient ingredient, {String? subtitle}) {
    final on = _checked.contains(ingredient.id);
    return CheckboxListTile(
      key: ValueKey(ingredient.id),
      value: on,
      tileColor: on ? context.palette.leafSoft.withValues(alpha: 0.45) : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      secondary: IngredientImage(ingredient.id),
      title: Text(ingredient.nomIn(context.lang), style: on ? const TextStyle(fontWeight: FontWeight.w600) : null),
      subtitle: subtitle == null ? null : Text(subtitle),
      onChanged: (on) => setState(() {
        on! ? _checked.add(ingredient.id) : _checked.remove(ingredient.id);
        on ? _refused.remove(ingredient.id) : _refused.add(ingredient.id);
      }),
    );
  }
}
