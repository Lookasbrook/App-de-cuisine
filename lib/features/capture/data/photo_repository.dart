import 'dart:convert';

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
  /// Null when the user cancels. A receipt keeps more detail: its print is small.
  Future<Photo?> pick({required bool camera, PhotoScanMode mode = PhotoScanMode.food});

  /// Sends the photo with the request itself: one round trip, and it is never stored anywhere.
  Future<Detection> analyse(Photo photo, {PhotoScanMode mode = PhotoScanMode.food});

  /// Wakes the server while the person aims, so that the answer comes fast.
  Future<void> wake();
}

class FunctionsPhotoRepository implements PhotoRepository {
  @override
  Future<Photo?> pick({required bool camera, PhotoScanMode mode = PhotoScanMode.food}) async {
    // Enough to read a label, about ten times lighter than the original: this is what makes the answer fast.
    // A long receipt has 60 lines of small print: at that size they blur together.
    final (side, quality) = mode == PhotoScanMode.receipt ? (2048.0, 80) : (1280.0, 72);
    try {
      final file = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: side,
        maxHeight: side,
        imageQuality: quality,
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
      throw const Failure('L’appareil photo ne s’ouvre pas.', en: 'I can’t open the camera.', reason: 'appareil');
    }
  }

  @override
  Future<Detection> analyse(Photo photo, {PhotoScanMode mode = PhotoScanMode.food}) async {
    final result = await appFunctions.httpsCallable('analyserPhoto').call<Object?>({
      'image': base64Encode(photo.bytes),
      'mode': mode.id,
    });
    final data = Map<String, dynamic>.from(result.data! as Map);
    // A server that gives no confidence is taken at its word.
    bool sure(Map<String, dynamic> i) => i['confiance'] is! num || (i['confiance'] as num) >= Detection.sureFrom;
    final seen = readMaps(data['ingredients']).where((i) => readString(i['ingredientId']).isNotEmpty);
    return Detection(
      ingredientIds: [
        for (final i in seen)
          if (sure(i)) readString(i['ingredientId']),
      ],
      unsure: [
        for (final i in seen)
          if (!sure(i)) readString(i['ingredientId']),
      ],
      trouble: PhotoTrouble.fromId(data['qualite']),
      ignored: readInt(data['ignores']),
      demo: data['demo'] == true,
      mode: mode,
    );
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
