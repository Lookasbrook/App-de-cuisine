import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../app/l10n/lang.dart';
import 'continuous_listening.dart';
import 'firebase/firebase_bootstrap.dart';

/// Reads text aloud.
abstract interface class Speaker {
  /// Ends with the last word, or when it is stopped.
  Future<void> speak(String text, Lang lang);
  Future<void> stop();
}

/// Turns the voice into text with the phone's recognizer: a short phrase, or a long explanation when continuous.
abstract interface class Dictation {
  /// False when the phone has no recognizer or the person refused the microphone.
  ///
  /// A short phrase ends by itself: [onWords] ends with one call where done is true, after the last words, a silence, a
  /// timeout or an error.
  ///
  /// With [continuous], silences end nothing: [onWords] gets everything said since the start, and done is true once,
  /// after [stop], at [ContinuousListening.limit], or when the recognizer keeps failing.
  Future<bool> start({
    required Lang lang,
    required void Function(String words, bool done) onWords,
    bool continuous = false,
  });
  Future<void> stop();
}

String _locale(Lang lang) => lang == Lang.en ? 'en-CA' : 'fr-CA';

/// Kept short (~260 chars, ~5–7s generation) so each piece stays well under the server timeout while prefetching the next.
const _maxSpoken = 260;

/// [text] within what the server accepts, cut after a sentence, else between two words.
@visibleForTesting
String textForVoice(String text) {
  if (text.length <= _maxSpoken) return text;
  // One more character: the space after a sentence or a word that ends right at the limit.
  final head = text.substring(0, _maxSpoken + 1);
  final sentence = head.lastIndexOf(RegExp(r'[.!?…](?=\s)'));
  if (sentence > 0) return head.substring(0, sentence + 1);
  final space = head.lastIndexOf(RegExp(r'\s'));
  if (space > 0) return head.substring(0, space).trimRight();
  // Never through the middle of an emoji.
  final splitsPair = (head.codeUnitAt(_maxSpoken - 1) & 0xFC00) == 0xD800;
  return head.substring(0, splitsPair ? _maxSpoken - 1 : _maxSpoken);
}

/// All of [text], in pieces the server accepts. Only the spaces between two pieces are left out.
@visibleForTesting
List<String> chunksForVoice(String text) {
  final chunks = <String>[];
  var rest = text.trim();
  while (rest.isNotEmpty) {
    final chunk = textForVoice(rest);
    chunks.add(chunk);
    rest = _after(chunk, rest);
  }
  return chunks;
}

/// What is left of [text] once its first piece, [chunk], was read.
String _after(String chunk, String text) => text.substring(chunk.length).trimLeft();

/// A sound ready to play, and its format.
typedef SpokenAudio = ({Uint8List bytes, String mimeType});

/// The formats every phone plays.
const _playable = {'audio/wav', 'audio/mpeg', 'audio/mp3'};

/// The sound in an answer of `parlerTexte`, or null when there is none we can play (demo, unknown format).
@visibleForTesting
SpokenAudio? spokenAudio(Object? data) {
  if (data is! Map) return null;
  final audio = data['audioBase64'];
  // "audio/mpeg; rate=24000" is still audio/mpeg.
  final mimeType = '${data['mimeType']}'.split(';').first.trim().toLowerCase();
  if (audio is! String || audio.isEmpty || !_playable.contains(mimeType)) return null;
  return (bytes: base64Decode(audio), mimeType: mimeType);
}

/// The natural voice of our server, or the phone's own voice when it cannot answer: offline, slow, daily limit, demo.
/// The text read aloud goes to the server; it is never stored there or written in its logs.
class AiSpeaker implements Speaker {
  AiSpeaker({
    Future<SpokenAudio?> Function(String text, Lang lang)? fetchAudio,
    Future<void> Function(SpokenAudio audio)? playAudio,
    Future<void> Function()? stopAudio,
    Speaker? fallback,
  }) : _fetch = fetchAudio ?? _fetchFromServer,
       _givenPlay = playAudio,
       _givenStop = stopAudio,
       _givenFallback = fallback;

  static const maxCached = 30;

  final Future<SpokenAudio?> Function(String text, Lang lang) _fetch;
  final Future<void> Function(SpokenAudio audio)? _givenPlay;
  final Future<void> Function()? _givenStop;
  final Speaker? _givenFallback;

  late final _player = _SoundPlayer();
  late final Speaker _fallback = _givenFallback ?? DeviceSpeaker();

  /// Least recently heard first.
  final _heard = <String, SpokenAudio>{};

  /// Changes with every speak() and stop(): whatever was waiting for an older one gives up.
  int _session = 0;

  @override
  Future<void> speak(String text, Lang lang) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final session = ++_session;
    await _silence();
    if (session != _session) return;
    // What was not heard to its end yet.
    var rest = trimmed;
    try {
      final chunks = chunksForVoice(trimmed);
      var loading = _audio(chunks.first, lang);
      for (var i = 0; i < chunks.length; i++) {
        final audio = await loading;
        if (session != _session) return;
        if (audio == null) break;
        final playing = (_givenPlay ?? _player.play)(audio);
        // Loaded while this one plays, to go on without a silence. Its error waits for its turn.
        if (i + 1 < chunks.length) loading = _audio(chunks[i + 1], lang)..ignore();
        await playing;
        if (session != _session) return;
        rest = _after(chunks[i], rest);
      }
    } catch (error) {
      debugPrint('[voix] $error');
    }
    // Stopped meanwhile: the phone's voice must stay silent too.
    if (session != _session || rest.isEmpty) return;
    await _fallback.speak(rest, lang);
  }

  Future<SpokenAudio?> _audio(String text, Lang lang) async {
    final key = '${lang.code}:$text';
    final audio = _heard.remove(key) ?? await _fetch(text, lang);
    if (audio == null) return null;
    _heard[key] = audio;
    if (_heard.length > maxCached) _heard.remove(_heard.keys.first);
    return audio;
  }

  @override
  Future<void> stop() {
    _session++;
    return _silence();
  }

  Future<void> _silence() async {
    try {
      await (_givenStop ?? _player.stop)();
    } catch (error) {
      debugPrint('[voix] $error');
    }
    try {
      await _fallback.stop();
    } catch (error) {
      debugPrint('[voix] $error');
    }
  }

  Future<void> dispose() async {
    await stop();
    _heard.clear();
  }

  /// Null when the server has no voice to give (demo).
  static Future<SpokenAudio?> _fetchFromServer(String text, Lang lang) async {
    const limit = Duration(seconds: 12);
    final result = await appFunctions
        .httpsCallable('parlerTexte', options: HttpsCallableOptions(timeout: limit))
        .call<Object?>({'texte': text, 'langue': lang.code})
        .timeout(limit);
    return spokenAudio(result.data);
  }
}

/// Plays one sound at a time. A new player for each: a late event of the previous one can never end the next.
class _SoundPlayer {
  /// Far longer than any text we read: if the system pauses the sound for good, the wait still ends.
  static const _longest = Duration(minutes: 2);

  AudioPlayer? _player;
  Completer<void>? _done;

  /// Call [stop] first. No wait before the player is known here: a stop() would find nothing to stop.
  Future<void> play(SpokenAudio audio) async {
    final player = _player = AudioPlayer();
    final done = _done = Completer<void>();
    // Listened to before anything can fail, so that an error is never left without a listener.
    final ended = done.future.timeout(_longest, onTimeout: () {});
    unawaited(ended.catchError((Object _) {}));
    final events = player.onPlayerComplete.listen(
      (_) {
        if (!done.isCompleted) done.complete();
      },
      onError: (Object error) {
        if (!done.isCompleted) done.completeError(error);
      },
    );
    try {
      // Heard with the silent switch on, and out loud again after the microphone was used.
      await player.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {AVAudioSessionOptions.duckOthers},
          ),
          android: const AudioContextAndroid(
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
        ),
      );
      if (done.isCompleted) return await ended;
      await player.setSource(BytesSource(audio.bytes, mimeType: audio.mimeType));
      // Stopped while the sound was loading.
      if (done.isCompleted) return await ended;
      await player.resume();
      await ended;
    } finally {
      if (identical(_player, player)) {
        _player = null;
        _done = null;
      }
      try {
        await events.cancel();
        await player.dispose();
      } catch (error) {
        // Already heard: failing here would have the phone read it all again.
        debugPrint('[voix] $error');
      }
    }
  }

  Future<void> stop() async {
    final player = _player;
    final done = _done;
    _player = null;
    _done = null;
    if (player == null) return;
    try {
      // Silent before the caller goes on: it may be about to open the microphone.
      await player.stop();
    } finally {
      if (done != null && !done.isCompleted) done.complete();
    }
  }
}

/// How much better than the ordinary voice, as iOS then Android name it. Anything else is ordinary.
const _voiceRanks = {'premium': 3, 'enhanced': 2, 'very high': 2};

/// The best installed voice of exactly this [locale], or null when none is better than the ordinary one.
@visibleForTesting
Map<String, String>? bestVoice(Object? voices, String locale) {
  if (voices is! List) return null;
  final wanted = locale.toLowerCase();
  Map<String, String>? best;
  var bestRank = 0;
  for (final voice in voices.whereType<Map<Object?, Object?>>()) {
    if ('${voice['locale']}'.replaceAll('_', '-').toLowerCase() != wanted) continue;
    // This voice is also the one for when there is no network.
    if ('${voice['network_required']}' == '1') continue;
    final rank = _voiceRanks['${voice['quality']}'.toLowerCase()] ?? 0;
    if (rank <= bestRank) continue;
    bestRank = rank;
    best = {
      for (final key in ['name', 'locale', 'identifier'])
        if (voice[key] != null) key: '${voice[key]}',
    };
  }
  return best;
}

/// The phone's own voice: free, offline, nothing leaves the phone.
class DeviceSpeaker implements Speaker {
  final _tts = FlutterTts();

  /// Changes with every speak() and stop(): a stop during the preparation below must not be lost.
  int _session = 0;

  Future<void> _preferBestVoice(String locale) async {
    try {
      final voice = bestVoice(await _tts.getVoices, locale);
      if (voice != null) await _tts.setVoice(voice);
    } catch (error) {
      // The ordinary voice of the language is already set.
      debugPrint('[voix] $error');
    }
  }

  @override
  Future<void> speak(String text, Lang lang) async {
    final session = ++_session;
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
      if (available) await _preferBestVoice(locale);
      if (session != _session) return;
      await _tts.speak(text);
    } catch (error) {
      // A comfort: the text stays on screen when the voice fails.
      debugPrint('[voix] $error');
    }
  }

  @override
  Future<void> stop() async {
    _session++;
    try {
      await _tts.stop();
    } catch (error) {
      debugPrint('[voix] $error');
    }
  }
}

class DeviceDictation implements Dictation {
  final _speech = SpeechToText();
  ContinuousListening? _continuous;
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
  Future<bool> start({
    required Lang lang,
    required void Function(String words, bool done) onWords,
    bool continuous = false,
  }) async {
    try {
      // One microphone: a long dictation still open gives its words back first.
      await _continuous?.stop();
      _continuous = null;
      _ready =
          _ready ||
          await _speech.initialize(
            onError: (error) {
              debugPrint('[dictée] ${error.errorMsg}');
              if (_continuous case final long?) {
                long.burstFailed(error.errorMsg);
              } else {
                _finish();
              }
            },
            onStatus: (status) {
              if (status != SpeechToText.doneStatus && status != SpeechToText.notListeningStatus) return;
              if (_continuous case final long?) {
                long.burstEnded();
              } else {
                _finish();
              }
            },
          );
      if (!_ready) return false;
      _locales ??= [for (final l in await _speech.locales()) l.localeId.replaceAll('-', '_')];
      if (continuous) {
        _onWords = null;
        final long = _continuous = ContinuousListening(
          listen: (onBurst) => _speech.listen(
            onResult: (result) => onBurst(result.recognizedWords, result.finalResult),
            // No limit of ours: the phone ends each burst when it must.
            listenOptions: SpeechListenOptions(
              localeId: _recognizer(lang),
              partialResults: true,
              cancelOnError: true,
              listenMode: ListenMode.dictation,
            ),
          ),
          stopListening: _speech.stop,
          isListening: () => _speech.isListening,
          onWords: onWords,
        );
        await long.start();
        return true;
      }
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
      _continuous = null;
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
    if (_continuous case final long?) {
      await long.stop();
      if (identical(_continuous, long)) _continuous = null;
      return;
    }
    _onWords = null;
    try {
      await _speech.stop();
    } catch (error) {
      debugPrint('[dictée] $error');
    }
  }
}

final speakerProvider = Provider<Speaker>((ref) {
  final speaker = AiSpeaker();
  ref.onDispose(speaker.dispose);
  return speaker;
});
final dictationProvider = Provider<Dictation>((ref) => DeviceDictation());
