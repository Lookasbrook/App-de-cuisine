import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/failure.dart';
import '../../../core/firebase/firebase_bootstrap.dart';
import '../../../core/json.dart';
import '../../ingredients/domain/detection.dart';
import '../domain/photo.dart';

abstract interface class PhotoRepository {
  /// Null when the user cancels.
  Future<Photo?> pick({required bool camera});

  /// Uploads for analysis and returns the storage path. The server deletes it.
  Future<String> upload(String uid, Photo photo);
  Future<Detection> analyse(String path);
}

class FirebasePhotoRepository implements PhotoRepository {
  @override
  Future<Photo?> pick({required bool camera}) async {
    try {
      final file = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
        requestFullMetadata: false,
      );
      return file == null ? null : Photo.check(await file.readAsBytes());
    } on PlatformException catch (error) {
      if (error.code.contains('denied')) {
        throw const Failure(
          'L’accès aux photos est refusé. Tu peux le changer dans les réglages.',
          en: 'Photo access is denied. You can change this in Settings.',
          reason: 'acces_refuse',
        );
      }
      throw const Failure(
        'Je n’arrive pas à ouvrir l’appareil photo.',
        en: 'I can’t open the camera.',
        reason: 'appareil',
      );
    }
  }

  @override
  Future<String> upload(String uid, Photo photo) async {
    final path = 'photos/$uid/${DateTime.now().microsecondsSinceEpoch}.${photo.extension}';
    final data = Uint8List.fromList(photo.bytes);
    await FirebaseStorage.instance.ref(path).putData(data, SettableMetadata(contentType: photo.contentType));
    return path;
  }

  @override
  Future<Detection> analyse(String path) async {
    final result = await appFunctions.httpsCallable('analyserPhoto').call<Object?>({'photoPath': path});
    final data = Map<String, dynamic>.from(result.data! as Map);
    return Detection(
      ingredientIds: [for (final i in readMaps(data['ingredients'])) readString(i['ingredientId'])],
      ignored: readInt(data['ignores']),
    );
  }
}

final photoRepositoryProvider = Provider<PhotoRepository>((ref) => FirebasePhotoRepository());
