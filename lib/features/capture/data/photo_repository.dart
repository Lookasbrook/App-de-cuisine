import 'dart:convert';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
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

  /// Sends the photo with the request itself: one round trip, and it is never stored anywhere.
  Future<Detection> analyse(Photo photo);

  /// Only for the kitchen set-up assistant, which reads the photo from storage then deletes it.
  Future<String> upload(String uid, Photo photo);

  /// Wakes the server while the person aims, so that the answer comes fast.
  Future<void> wake();
}

class FunctionsPhotoRepository implements PhotoRepository {
  @override
  Future<Photo?> pick({required bool camera}) async {
    try {
      final file = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        // Enough to read a label, about ten times lighter than the original: this is what makes the answer fast.
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 72,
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
  Future<Detection> analyse(Photo photo) async {
    final result = await appFunctions.httpsCallable('analyserPhoto').call<Object?>({
      'image': base64Encode(photo.bytes),
    });
    final data = Map<String, dynamic>.from(result.data! as Map);
    return Detection(
      ingredientIds: [for (final i in readMaps(data['ingredients'])) readString(i['ingredientId'])],
      ignored: readInt(data['ignores']),
      demo: data['demo'] == true,
    );
  }

  @override
  Future<String> upload(String uid, Photo photo) async {
    final path = 'photos/$uid/${DateTime.now().microsecondsSinceEpoch}.${photo.extension}';
    final data = Uint8List.fromList(photo.bytes);
    await FirebaseStorage.instance.ref(path).putData(data, SettableMetadata(contentType: photo.contentType));
    return path;
  }

  @override
  Future<void> wake() async {
    try {
      await appFunctions.httpsCallable('analyserPhoto').call<Object?>({'reveil': true});
    } catch (error) {
      debugPrint('[photo] réveil : $error');
    }
  }
}

final photoRepositoryProvider = Provider<PhotoRepository>((ref) => FunctionsPhotoRepository());
