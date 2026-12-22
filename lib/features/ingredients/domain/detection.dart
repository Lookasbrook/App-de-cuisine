import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the photo analysis saw, waiting for the user to confirm.
class Detection {
  const Detection({required this.ingredientIds, this.ignored = 0, this.demo = false});

  final List<String> ingredientIds;
  final int ignored;

  /// Sample answer from the demo AI: it did not look at the picture.
  final bool demo;
}

class DetectionNotifier extends Notifier<Detection?> {
  @override
  Detection? build() => null;

  void set(Detection? detection) => state = detection;
}

final detectionProvider = NotifierProvider<DetectionNotifier, Detection?>(DetectionNotifier.new);
