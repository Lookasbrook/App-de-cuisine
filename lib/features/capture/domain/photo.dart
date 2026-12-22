import 'dart:typed_data';

import '../../../core/failure.dart';

class Photo {
  const Photo._(this.bytes, this.contentType, this.extension);

  final Uint8List bytes;
  final String contentType;
  final String extension;

  /// What the server accepts in one request (4 MB once encoded).
  static const maxBytes = 3 * 1024 * 1024;

  /// Reads the format from the content, not from the file name. Same limits as `analyserPhoto`.
  factory Photo.check(Uint8List bytes) {
    if (bytes.length >= maxBytes) {
      throw const Failure(
        'Cette photo est trop lourde. Prends-en une autre.',
        en: 'This photo is too large. Take another one.',
        reason: 'taille',
      );
    }
    bool at(int offset, List<int> signature) =>
        bytes.length >= offset + signature.length &&
        [for (final (i, b) in signature.indexed) bytes[offset + i] == b].every((same) => same);
    if (at(0, const [0xFF, 0xD8, 0xFF])) return Photo._(bytes, 'image/jpeg', 'jpg');
    if (at(0, const [0x89, 0x50, 0x4E, 0x47])) return Photo._(bytes, 'image/png', 'png');
    if (at(0, 'RIFF'.codeUnits) && at(8, 'WEBP'.codeUnits)) return Photo._(bytes, 'image/webp', 'webp');
    throw const Failure(
      'Ce format d’image n’est pas pris en charge. Choisis une photo JPEG ou PNG.',
      en: 'This image format isn’t supported. Choose a JPEG or PNG photo.',
      reason: 'format',
    );
  }
}
