import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _folder = 'assets/ingredients/';

/// Ids of the ingredients that ship an image, read once from the asset manifest at startup.
final ingredientImagesProvider = Provider<Set<String>>((ref) => const {});

Future<Set<String>> loadIngredientImages([AssetBundle? bundle]) async {
  final manifest = await AssetManifest.loadFromAssetBundle(bundle ?? rootBundle);
  return {
    for (final path in manifest.listAssets())
      if (path.startsWith(_folder) && path.endsWith('.webp')) path.substring(_folder.length, path.length - 5),
  };
}

/// A small rounded picture of an ingredient. Without its image: an empty space of the same size, so that names
/// stay aligned with their neighbours; nothing at all while the app ships no images.
class IngredientImage extends ConsumerWidget {
  const IngredientImage(this.id, {super.key, this.size = 40});

  final String id;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final images = ref.watch(ingredientImagesProvider);
    if (images.isEmpty) return const SizedBox.shrink();
    if (!images.contains(id)) return SizedBox.square(dimension: size);
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(size / 4),
      child: Image.asset(
        '$_folder$id.webp',
        width: size,
        height: size,
        cacheWidth: pixels,
        fit: BoxFit.cover,
        excludeFromSemantics: true, // the name sits right next to it
        errorBuilder: (_, _, _) => SizedBox.square(dimension: size),
      ),
    );
  }
}
