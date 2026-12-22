import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../ingredients/domain/detection.dart';
import '../data/photo_repository.dart';
import '../domain/photo.dart';
import 'scan_line.dart';

class PhotoScreen extends ConsumerStatefulWidget {
  const PhotoScreen({super.key});

  @override
  ConsumerState<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends ConsumerState<PhotoScreen> {
  Photo? _photo;
  bool _busy = false;
  Failure? _failure;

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
      final photo = await repository.pick(camera: camera);
      if (photo == null || !mounted) return;
      analytics.log('photo_prise', {'source': camera ? 'appareil' : 'galerie'});
      setState(() => _photo = photo);
      final detection = await repository.analyse(photo);
      analytics.log('photo_analysee', {'nb': detection.ingredientIds.length, 'ignores': detection.ignored});
      if (!mounted) return;
      ref.read(detectionProvider.notifier).set(detection);
      context.pushReplacement('/ingredients?suite=cuisines');
    } catch (error) {
      final failure = Failure.from(error);
      analytics.log('photo_echouee', {'raison': failure.reason});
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

  void _useList() => context.pushReplacement('/ingredients?suite=cuisines');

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
              child: LoadingView(label: context.t('Je regarde ta photo…', 'Looking at your photo…')),
            ),
          ],
        ),
        (_, final failure?) => MessageView(
          icon: Icons.no_photography_outlined,
          message: failure.message,
          actions: [
            FilledButton(onPressed: _useList, child: Text(context.t('Utiliser la liste', 'Use the list'))),
            OutlinedButton(
              onPressed: () => setState(() => _failure = null),
              child: Text(context.t('Reprendre une photo', 'Retake the photo')),
            ),
          ],
        ),
        _ => MessageView(
          icon: Icons.photo_camera_outlined,
          message: context.t(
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
      },
    ),
  );
}
