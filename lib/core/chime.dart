import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Rings when a cooking timer ends. The system alert sound is silent on phones, hence a real sound file.
abstract interface class Chime {
  Future<void> ring();
}

class AudioChime implements Chime {
  AudioPlayer? _player;

  @override
  Future<void> ring() async {
    await HapticFeedback.vibrate();
    await (_player ??= AudioPlayer()).play(AssetSource('minuteur.wav', mimeType: 'audio/wav'));
  }
}

final chimeProvider = Provider<Chime>((ref) => AudioChime());
