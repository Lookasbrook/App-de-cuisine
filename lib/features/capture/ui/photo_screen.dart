import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../ingredients/domain/detection.dart';
import '../../subscription/subscription_providers.dart';
import '../../subscription/ui/subscription_actions.dart';
import '../data/photo_repository.dart';
import '../domain/photo.dart';
import 'scan_line.dart';

/// Says what to change for the next photo to work.
Failure troubleFailure(PhotoTrouble trouble, [PhotoScanMode mode = PhotoScanMode.food]) => switch (trouble) {
  PhotoTrouble.blurry when mode == PhotoScanMode.receipt => const Failure(
    'La facture est illisible. Pose-la à plat, bien éclairée, et approche le téléphone.',
    en: 'The receipt can’t be read. Lay it flat in good light and move the phone closer.',
    reason: 'facture_floue',
  ),
  PhotoTrouble.noFood when mode == PhotoScanMode.receipt => const Failure(
    'Aucun aliment sur cette facture. Cadre la liste des articles, du premier au dernier.',
    en: 'No food on this receipt. Frame the list of items, from first to last.',
    reason: 'facture_sans_aliment',
  ),
  PhotoTrouble.dark => const Failure(
    'La photo est trop sombre. Allume la lumière ou le flash, puis reprends-la.',
    en: 'The photo is too dark. Turn on a light or the flash, then retake it.',
    reason: 'photo_sombre',
  ),
  PhotoTrouble.blurry => const Failure(
    'La photo est floue. Tiens le téléphone bien stable, un peu plus près.',
    en: 'The photo is blurry. Hold the phone steady, a little closer.',
    reason: 'photo_floue',
  ),
  PhotoTrouble.noFood => const Failure(
    'Aucun aliment sur cette photo. Cadre une tablette du frigo ou tes courses étalées.',
    en: 'No food in this photo. Frame one fridge shelf, or your groceries spread out.',
    reason: 'photo_sans_aliment',
  ),
};

/// One photo was read. The same numbers for food and for a receipt, under two names.
void logDetection(Analytics analytics, Detection detection) => analytics.log(
  detection.mode == PhotoScanMode.receipt ? 'facture_analysee' : 'photo_analysee',
  {'nb': detection.ingredientIds.length, 'doutes': detection.unsure.length, 'ignores': detection.ignored},
);

/// Added to the photo events shared by both modes; nothing for food, as before.
Map<String, Object> modeParameter(PhotoScanMode mode) => {if (mode == PhotoScanMode.receipt) 'mode': mode.id};

class PhotoScreen extends ConsumerStatefulWidget {
  const PhotoScreen({super.key, this.mode = PhotoScanMode.food});

  final PhotoScanMode mode;

  @override
  ConsumerState<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends ConsumerState<PhotoScreen> {
  late PhotoScanMode _mode = widget.mode;
  Photo? _photo;
  bool _busy = false;
  Failure? _failure;

  bool get _receipt => _mode == PhotoScanMode.receipt;

  /// After a receipt the groceries are put away; after a photo of the fridge, one looks for a dish.
  String get _next => _receipt ? '/ingredients' : '/ingredients?suite=cuisines';

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(photoRepositoryProvider).wake());
    // Straight to the camera: the person asked for a photo, not for a page about photos.
    if (!kIsWeb) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _take(camera: true) : null);
  }

  Future<void> _take({required bool camera}) async {
    if (_busy) return;
    final analytics = ref.read(analyticsProvider);
    final repository = ref.read(photoRepositoryProvider);
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final photo = await repository.pick(camera: camera, mode: _mode);
      if (photo == null || !mounted) return;
      analytics.log('photo_prise', {'source': camera ? 'appareil' : 'galerie', ...modeParameter(_mode)});
      setState(() => _photo = photo);
      final detection = await repository.analyse(photo, mode: _mode);
      logDetection(analytics, detection);
      if (!mounted) return;
      // Nothing to correct on the list: better to say why and take it again.
      if (detection.isEmpty && detection.trouble != null) throw troubleFailure(detection.trouble!, _mode);
      ref.read(detectionProvider.notifier).set(detection);
      context.pushReplacement(_next);
    } catch (error) {
      final failure = Failure.from(error);
      analytics.log('photo_echouee', {'raison': failure.reason, ...modeParameter(_mode)});
      if (mounted) setState(() => _failure = failure);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _photo = null;
        });
      }
    }
  }

  void _useList() => context.pushReplacement(_next);

  /// The choice stays above the message, so that a receipt taken in the wrong mode is one tap away from right.
  Widget _withModes(BuildContext context, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: SegmentedButton<PhotoScanMode>(
          style: SegmentedButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            side: BorderSide(color: context.palette.line, width: 1.5),
            backgroundColor: context.palette.card,
            selectedBackgroundColor: context.palette.leafSoft,
            selectedForegroundColor: context.palette.leafDeep,
            foregroundColor: context.palette.muted,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
          segments: [
            ButtonSegment(
              value: PhotoScanMode.food,
              label: Text(context.t('Aliments / Frigo', 'Food / Fridge'), textAlign: TextAlign.center),
            ),
            ButtonSegment(
              value: PhotoScanMode.receipt,
              label: Text(context.t('Facture d’épicerie', 'Grocery receipt'), textAlign: TextAlign.center),
            ),
          ],
          selected: {_mode},
          showSelectedIcon: false,
          onSelectionChanged: _busy
              ? null
              : (value) => setState(() {
                  _mode = value.first;
                  _failure = null;
                }),
        ),
      ),
      Expanded(child: child),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.t('Photo', 'Photo'))),
    body: PageBody(
      child: switch ((_photo, _failure)) {
        (final photo?, _) => Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.memory(
                        photo.bytes,
                        fit: BoxFit.cover,
                        semanticLabel: context.t('Ta photo', 'Your photo'),
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                      const ScanLine(),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: LoadingView(
                label: _receipt
                    ? context.t('Lecture de la facture…', 'Reading the receipt…')
                    : context.t('Analyse de la photo…', 'Analysing the photo…'),
              ),
            ),
          ],
        ),
        (_, final failure?) => _withModes(
          context,
          MessageView(
            icon: Icons.no_photography_outlined,
            message: failure.messageIn(context.lang),
            // Another photo would be refused until tomorrow, unless the person just took Ribo+.
            actions: isDailyLimit(failure) && !ref.watch(isPremiumProvider)
                ? [
                    const UpgradeButton(),
                    OutlinedButton(onPressed: _useList, child: Text(context.t('Utiliser la liste', 'Use the list'))),
                  ]
                : [
                    FilledButton(onPressed: _useList, child: Text(context.t('Utiliser la liste', 'Use the list'))),
                    OutlinedButton(
                      onPressed: () => setState(() => _failure = null),
                      child: Text(context.t('Reprendre une photo', 'Retake the photo')),
                    ),
                  ],
          ),
        ),
        _ => _withModes(
          context,
          MessageView(
            icon: _receipt ? Icons.receipt_long_outlined : Icons.photo_camera_outlined,
            message: _receipt
                ? context.t(
                    'Photographie ta facture bien à plat, en entier. Tu confirmes avant que tout soit rangé. La photo n’est jamais enregistrée.',
                    'Take a photo of your whole receipt, laid flat. You confirm before anything is put away. The photo is never saved.',
                  )
                : context.t(
                    'Photographie ton frigo ou tes courses. La photo n’est jamais enregistrée.',
                    'Take a photo of your fridge or groceries. The photo is never saved.',
                  ),
            actions: [
              FilledButton(
                onPressed: _busy ? null : () => _take(camera: true),
                child: Text(context.t('Prendre une photo', 'Take a photo')),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _take(camera: false),
                child: Text(context.t('Choisir une photo', 'Choose a photo')),
              ),
              TextButton(onPressed: _useList, child: Text(context.t('Utiliser la liste', 'Use the list'))),
            ],
          ),
        ),
      },
    ),
  );
}
