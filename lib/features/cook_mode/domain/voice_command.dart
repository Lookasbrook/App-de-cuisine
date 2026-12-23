import '../../../core/json.dart';

/// What busy hands can ask for. A handful of words matched on the phone: no model, and nothing is guessed.
enum VoiceCommand {
  next({'suivant', 'suivante', 'ensuite', 'continue', 'next'}),
  back({'retour', 'precedent', 'precedente', 'back', 'previous'}),
  repeat({'repete', 'repeter', 'relis', 'relire', 'encore', 'repeat', 'again'}),
  timer({'minuteur', 'chrono', 'chronometre', 'minuterie', 'timer'}),
  stop({'stop', 'arrete', 'arreter', 'silence', 'quiet'});

  const VoiceCommand(this.words);

  final Set<String> words;

  /// Null when nothing is asked for, or two different things are: a long sentence is a conversation in the kitchen.
  static VoiceCommand? of(String said) {
    final heard = fold(said).split(RegExp('[^a-z]+')).where((w) => w.isNotEmpty).toList();
    if (heard.length > 5) return null;
    // « Arrête le minuteur » stops, it does not start one.
    if (heard.any(stop.words.contains)) return stop;
    final found = {
      for (final c in values)
        if (heard.any(c.words.contains)) c,
    };
    return found.length == 1 ? found.single : null;
  }
}
