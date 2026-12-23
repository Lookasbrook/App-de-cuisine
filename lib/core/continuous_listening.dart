import 'dart:async';

import 'package:flutter/foundation.dart';

/// Keeps listening through the pauses and time limits of the phone's recognizer, which hears one burst at a time: each
/// burst is kept, and a new one is opened until [stop].
class ContinuousListening {
  ContinuousListening({
    required this._listen,
    required this._stopListening,
    required this._isListening,
    required void Function(String words, bool done) this._onWords,
  });

  /// Nobody dictates this long: a phone forgotten on the table must not listen for ever.
  static const limit = Duration(minutes: 20);

  /// Long enough for the final words of a burst, which can come after its end is announced.
  static const restartDelay = Duration(milliseconds: 400);

  /// Some phones end a burst without a word.
  static const checkEvery = Duration(seconds: 5);
  static const _finalWait = Duration(seconds: 1);
  static const maxFailures = 5;

  /// Opens one burst. Its words replace the previous ones of the same burst.
  final Future<void> Function(void Function(String words, bool isFinal) onBurst) _listen;
  final Future<void> Function() _stopListening;
  final bool Function() _isListening;

  /// Null once ended.
  void Function(String words, bool done)? _onWords;

  String _committed = '';
  String _burst = '';
  int _burstId = 0;
  bool _heardFinal = false;
  bool _failedBurst = false;

  /// Bursts in a row that failed for another reason than silence.
  int _failures = 0;
  Timer? _restarting;
  Timer? _check;
  Timer? _limit;
  Completer<void>? _lastWords;
  Future<void>? _stopping;

  bool get _active => _onWords != null && _stopping == null;

  String get _transcript => [_committed, _burst.trim()].where((t) => t.isNotEmpty).join(' ');

  /// Throws when the first burst cannot be opened.
  Future<void> start() async {
    _limit = Timer(limit, stop);
    _check = Timer.periodic(checkEvery, (_) {
      if (!_isListening()) _restartSoon();
    });
    try {
      await _open();
    } catch (_) {
      _onWords = null;
      _cancelTimers();
      rethrow;
    }
  }

  Future<void> _open() async {
    _committed = _transcript;
    _burst = '';
    _heardFinal = false;
    _failedBurst = false;
    final id = ++_burstId;
    await _listen((words, isFinal) {
      if (id != _burstId || _onWords == null) return;
      // An empty final result must not erase the words already heard.
      if (words.trim().isNotEmpty) {
        _burst = words;
        _failures = 0;
        _onWords?.call(_transcript, false);
      }
      if (!isFinal) return;
      _heardFinal = true;
      _completeLastWords();
      _restartSoon();
    });
    // Stopped while the microphone was opening: it must not stay open.
    if (!_active) await _stopListening();
  }

  /// The recognizer stopped by itself: silence or time limit.
  void burstEnded() => _restartSoon();

  void burstFailed(String error) {
    if (!_active) return;
    // Nobody spoke: that is not a failure.
    const silence = {'error_no_match', 'error_speech_timeout'};
    if (!silence.contains(error)) {
      if (error.contains('permission')) return _finish();
      _countFailure();
    }
    _restartSoon();
  }

  /// Once per burst: the same failure can be reported twice.
  void _countFailure() {
    if (_failedBurst) return;
    _failedBurst = true;
    _failures++;
  }

  void _restartSoon() {
    if (!_active || (_restarting?.isActive ?? false)) return;
    if (_failures >= maxFailures) return _finish();
    _restarting = Timer(restartDelay * (1 + _failures), _restart);
  }

  Future<void> _restart() async {
    try {
      if (_isListening()) {
        // A late signal about the previous burst: this one is fine.
        if (!_heardFinal) return;
        await _stopListening();
      }
      if (_active) await _open();
    } catch (error) {
      debugPrint('[dictée] $error');
      _countFailure();
      _restartSoon();
    }
  }

  /// Completes after the last words were given.
  Future<void> stop() => _stopping ??= _stop();

  Future<void> _stop() async {
    if (_onWords == null) return;
    _cancelTimers();
    final lastWords = _lastWords = Completer<void>();
    try {
      final open = _isListening();
      await _stopListening();
      if (open && !_heardFinal) await lastWords.future.timeout(_finalWait, onTimeout: () {});
    } catch (error) {
      debugPrint('[dictée] $error');
    }
    _finish();
  }

  void _completeLastWords() {
    final lastWords = _lastWords;
    if (lastWords != null && !lastWords.isCompleted) lastWords.complete();
  }

  void _cancelTimers() {
    _restarting?.cancel();
    _check?.cancel();
    _limit?.cancel();
  }

  void _finish() {
    final onWords = _onWords;
    _onWords = null;
    _cancelTimers();
    onWords?.call(_transcript, true);
  }
}
