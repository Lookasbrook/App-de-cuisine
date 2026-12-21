import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../auth/auth_providers.dart';
import '../../ingredients/domain/detection.dart';
import '../data/photo_repository.dart';
import '../domain/photo.dart';

class PhotoScreen extends ConsumerStatefulWidget {
  const PhotoScreen({super.key});

  @override
  ConsumerState<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends ConsumerState<PhotoScreen> {
  Photo? _photo;
  bool _busy = false;
  Failure? _failure;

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
      final path = await repository.upload(ref.read(currentUidProvider), photo);
      final detection = await repository.analyse(path);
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
    appBar: AppBar(title: const Text('Photo')),
    body: PageBody(
      child: switch ((_photo, _failure)) {
        (final photo?, _) => Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(
                    photo.bytes,
                    fit: BoxFit.contain,
                    semanticLabel: 'Ta photo',
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(24),
              child: LoadingView(label: 'Je regarde ta photo…'),
            ),
          ],
        ),
        (_, final failure?) => MessageView(
          icon: Icons.no_photography_outlined,
          message: failure.message,
          actions: [
            FilledButton(onPressed: _useList, child: const Text('Utiliser la liste')),
            OutlinedButton(onPressed: () => setState(() => _failure = null), child: const Text('Reprendre une photo')),
          ],
        ),
        _ => MessageView(
          icon: Icons.photo_camera_outlined,
          message: 'Photographie ton frigo ou tes courses. La photo est supprimée après l’analyse.',
          actions: [
            FilledButton(onPressed: _busy ? null : () => _take(camera: true), child: const Text('Prendre une photo')),
            OutlinedButton(
              onPressed: _busy ? null : () => _take(camera: false),
              child: const Text('Choisir une photo'),
            ),
            TextButton(onPressed: _useList, child: const Text('Utiliser la liste')),
          ],
        ),
      },
    ),
  );
}
