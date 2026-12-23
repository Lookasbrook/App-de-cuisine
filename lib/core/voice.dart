import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../app/l10n/lang.dart';

/// Reads text aloud with the phone's own voice: free, offline, nothing leaves the phone.
abstract interface class Speaker {
  /// Ends with the last word, or when it is stopped.
  Future<void> speak(String text, Lang lang);
  Future<void> stop();
}

/// Turns the voice into text with the phone's recognizer. Short phrases only: a question, a few sentences.
abstract interface class Dictation {
  /// False when the phone has no recognizer or the person refused the microphone.
  /// [onWords] always ends with one call where done is true: after the last words, a silence, a timeout or an error.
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
      await _tts.awaitSpeakCompletion(true);
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        // Heard with the silent switch on, and out loud again after the microphone was used.
        await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
          IosTextToSpeechAudioCategoryOptions.duckOthers,
        ], IosTextToSpeechAudioMode.spokenAudio);
      }
      // Not every phone has a Canadian voice: fall back to any voice of the language.
      final locale = _locale(lang);
      final available = await _tts.isLanguageAvailable(locale) == true;
      await _tts.setLanguage(available ? locale : (lang == Lang.en ? 'en-US' : 'fr-FR'));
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
    } catch (error) {
      debugPrint('[voix] $error');
    }
  }
}

class DeviceDictation implements Dictation {
  final _speech = SpeechToText();
  bool _ready = false;
  List<String>? _locales;
  void Function(String words, bool done)? _onWords;
  String _last = '';

  // Silence, timeout and errors end listening without a final result: close the session here, once.
  void _finish() {
    final onWords = _onWords;
    _onWords = null;
    onWords?.call(_last, true);
  }

  @override
  Future<bool> start({required Lang lang, required void Function(String words, bool done) onWords}) async {
    try {
      _ready =
          _ready ||
          await _speech.initialize(
            onError: (error) {
              debugPrint('[dictée] ${error.errorMsg}');
              _finish();
            },
            onStatus: (status) {
              if (status == SpeechToText.doneStatus || status == SpeechToText.notListeningStatus) _finish();
            },
          );
      if (!_ready) return false;
      _locales ??= [for (final l in await _speech.locales()) l.localeId.replaceAll('-', '_')];
      _onWords = onWords;
      _last = '';
      await _speech.listen(
        onResult: (result) {
          _last = result.recognizedWords;
          if (result.finalResult) {
            _finish();
          } else {
            _onWords?.call(_last, false);
          }
        },
        listenOptions: SpeechListenOptions(
          localeId: _recognizer(lang),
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

  /// Not every phone knows Canadian French: then any other French, rather than nothing.
  String _recognizer(Lang lang) {
    final wanted = _locale(lang).replaceAll('-', '_');
    final known = _locales ?? const <String>[];
    if (known.isEmpty || known.contains(wanted)) return wanted;
    return known.where((id) => id.startsWith('${lang.code}_')).firstOrNull ?? wanted;
  }

  @override
  Future<void> stop() async {
    _onWords = null;
    try {
      await _speech.stop();
    } catch (error) {
      debugPrint('[dictée] $error');
    }
  }
}

final speakerProvider = Provider<Speaker>((ref) => DeviceSpeaker());
final dictationProvider = Provider<Dictation>((ref) => DeviceDictation());
