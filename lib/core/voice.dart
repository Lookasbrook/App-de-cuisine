import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../app/l10n/lang.dart';

/// Reads text aloud with the phone's own voice: free, offline, nothing leaves the phone.
abstract interface class Speaker {
  Future<void> speak(String text, Lang lang);
  Future<void> stop();
}

/// Turns the voice into text with the phone's recognizer. Short phrases only: a question, a few sentences.
abstract interface class Dictation {
  /// False when the phone has no recognizer or the person refused the microphone.
  Future<bool> start({required Lang lang, required void Function(String words, bool done) onWords});
  Future<void> stop();
}

String _locale(Lang lang) => lang == Lang.en ? 'en-CA' : 'fr-CA';

class DeviceSpeaker implements Speaker {
  final _tts = FlutterTts();

  @override
  Future<void> speak(String text, Lang lang) async {
    try {
      await _tts.stop();
      await _tts.setLanguage(_locale(lang));
      await _tts.speak(text);
    } catch (error) {
      // A comfort: the text stays on screen when the voice fails.
      debugPrint('[voix] $error');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}

class DeviceDictation implements Dictation {
  final _speech = SpeechToText();
  bool _ready = false;

  @override
  Future<bool> start({required Lang lang, required void Function(String words, bool done) onWords}) async {
    try {
      _ready = _ready || await _speech.initialize();
      if (!_ready) return false;
      await _speech.listen(
        onResult: (result) => onWords(result.recognizedWords, result.finalResult),
        listenOptions: SpeechListenOptions(
          localeId: _locale(lang).replaceAll('-', '_'),
          partialResults: true,
          cancelOnError: true,
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 4),
        ),
      );
      return true;
    } catch (error) {
      debugPrint('[dictée] $error');
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _speech.stop();
    } catch (_) {}
  }
}

final speakerProvider = Provider<Speaker>((ref) => DeviceSpeaker());
final dictationProvider = Provider<Dictation>((ref) => DeviceDictation());
