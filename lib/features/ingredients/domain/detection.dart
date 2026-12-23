import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the person photographs: the food itself, or the receipt of a grocery run.
enum PhotoScanMode {
  food('aliments'),
  receipt('facture');

  const PhotoScanMode(this.id);

  /// Shared by the server (`mode`), the address (`/photo?mode=facture`) and Analytics.
  final String id;

  static PhotoScanMode fromId(String? id) => id == receipt.id ? receipt : food;
}

/// What spoiled a photo, when something did.
enum PhotoTrouble {
  dark('sombre'),
  blurry('floue'),
  noFood('sans_aliment');

  const PhotoTrouble(this.id);
  final String id;

  static PhotoTrouble? fromId(Object? id) => values.where((t) => t.id == id).firstOrNull;
}

/// What the photo analysis saw, waiting for the user to confirm.
class Detection {
  const Detection({
    required this.ingredientIds,
    this.unsure = const [],
    this.ignored = 0,
    this.trouble,
    this.demo = false,
    this.mode = PhotoScanMode.food,
  });

  /// Below this, the AI hesitates: the food is shown, never ticked in advance.
  static const sureFrom = 0.6;

  final List<String> ingredientIds;

  /// Seen without certainty: for the person to decide.
  final List<String> unsure;
  final int ignored;
  final PhotoTrouble? trouble;

  /// Sample answer from the demo AI: it did not look at the picture.
  final bool demo;
  final PhotoScanMode mode;

  bool get isEmpty => ingredientIds.isEmpty && unsure.isEmpty;

  /// Two photos of the same kitchen. What one of them shows clearly is no longer in doubt.
  Detection plus(Detection other) {
    final sure = {...ingredientIds, ...other.ingredientIds};
    return Detection(
      ingredientIds: [...sure],
      unsure: [
        ...{...unsure, ...other.unsure}.difference(sure),
      ],
      ignored: ignored + other.ignored,
      trouble: other.trouble,
      demo: demo || other.demo,
      mode: mode,
    );
  }
}

class DetectionNotifier extends Notifier<Detection?> {
  @override
  Detection? build() => null;

  void set(Detection? detection) => state = detection;
}

final detectionProvider = NotifierProvider<DetectionNotifier, Detection?>(DetectionNotifier.new);
