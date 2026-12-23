import 'dart:async';

import 'package:flutter/widgets.dart';

import 'lang.dart';
import 'screen_awake.dart';
import 'voice.dart';

/// Why a recording ended without being asked to.
enum RecordingNotice {
  /// The text field is full.
  full,

  /// The phone stopped listening.
  interrupted,
}

/// A long dictation written into [text], after what it already holds. The screen stays on meanwhile: a locked phone
/// stops listening.
class VoiceRecorder extends ChangeNotifier {
  VoiceRecorder({required this._dictation, required this._awake, required this.text, required this.maxLength});

  final Dictation _dictation;
  final ScreenAwake _awake;
  final TextEditingController text;
  final int maxLength;

  bool _recording = false;
  bool _stopRequested = false;
  Future<void>? _stopping;
  bool _disposed = false;
  RecordingNotice? _notice;
  Duration _elapsed = Duration.zero;
  Timer? _clock;
  String _before = '';

  /// Words of an older recording are ignored.
  int _session = 0;

  bool get recording => _recording;
  Duration get elapsed => _elapsed;
  RecordingNotice? get notice => _notice;

  /// False when the microphone is not available.
  Future<bool> start(Lang lang) async {
    if (_recording || _disposed) return true;
    final session = ++_session;
    _before = text.text.trim();
    _recording = true;
    _stopRequested = false;
    _stopping = null;
    _notice = null;
    _elapsed = Duration.zero;
    _clock = Timer.periodic(const Duration(seconds: 1), (clock) {
      _elapsed = Duration(seconds: clock.tick);
      notifyListeners();
    });
    unawaited(_awake.keepOn(true));
    notifyListeners();
    final started = await _dictation.start(
      lang: lang,
      continuous: true,
      onWords: (words, done) {
        if (session == _session && _recording) _hear(words, done);
      },
    );
    if (session == _session && !started) {
      if (_recording) _end();
      return false;
    }
    // Stopped while the phone was asking for the microphone: it must not stay open.
    if (started && !_recording) await _dictation.stop();
    return true;
  }

  void _hear(String words, bool done) {
    final all = [_before, words.trim()].where((t) => t.isNotEmpty).join(' ');
    final full = all.length > maxLength;
    final shown = full ? _cut(all) : all;
    // The cursor at the end: the field follows the latest words.
    text.value = TextEditingValue(
      text: shown,
      selection: TextSelection.collapsed(offset: shown.length),
    );
    if (full) _notice = RecordingNotice.full;
    if (done) {
      if (!_stopRequested) _notice ??= RecordingNotice.interrupted;
      _end();
    } else if (full) {
      unawaited(stop());
    }
  }

  /// Between two words.
  String _cut(String all) {
    final space = all.lastIndexOf(' ', maxLength);
    return all.substring(0, space > 0 ? space : maxLength);
  }

  /// Keeps everything heard: [text] is complete when this ends.
  Future<void> stop() async {
    if (!_recording) return;
    _stopRequested = true;
    await (_stopping ??= _stop());
  }

  Future<void> _stop() async {
    final session = _session;
    await _dictation.stop();
    if (session == _session && _recording) _end();
  }

  void clearNotice() {
    if (_notice == null) return;
    _notice = null;
    notifyListeners();
  }

  /// Stops at once, without waiting for the last words.
  Future<void> discard() async {
    _session++;
    _notice = null;
    if (_recording) _end();
    await _dictation.stop();
  }

  void _end() {
    _recording = false;
    _clock?.cancel();
    unawaited(_awake.keepOn(false));
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(discard());
    super.dispose();
  }
}
