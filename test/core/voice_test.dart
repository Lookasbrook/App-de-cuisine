import 'dart:async';
import 'dart:typed_data';

import 'package:app_cuisine/app/l10n/lang.dart';
import 'package:app_cuisine/core/continuous_listening.dart';
import 'package:app_cuisine/core/voice.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  final wav = Uint8List.fromList([1, 2, 3]);
  late FakeSpeaker device;
  late List<String> fetched;
  late List<Uint8List> played;

  setUp(() {
    device = FakeSpeaker();
    fetched = [];
    played = [];
  });

  AiSpeaker speaker({
    Future<Uint8List?> Function(String text, Lang lang)? fetch,
    Future<void> Function(Uint8List wav)? play,
    Future<void> Function()? stop,
  }) => AiSpeaker(
    fetchAudio: (text, lang) async {
      fetched.add('${lang.code}:$text');
      final bytes = fetch == null ? wav : await fetch(text, lang);
      return bytes == null ? null : (bytes: bytes, mimeType: 'audio/wav');
    },
    playAudio: (audio) async => play == null ? played.add(audio.bytes) : await play(audio.bytes),
    stopAudio: stop ?? () async {},
    fallback: device,
  );

  group('AiSpeaker', () {
    test('joue la voix IA, et une phrase répétée ne se redemande pas', () async {
      final voice = speaker();
      await voice.speak('Bonjour', Lang.fr);
      await voice.speak(' Bonjour ', Lang.fr);
      expect(fetched, ['fr:Bonjour']);
      expect(played, [wav, wav]);
      expect(device.spoken, isEmpty);
      await voice.speak('Bonjour', Lang.en);
      expect(fetched, ['fr:Bonjour', 'en:Bonjour']);
    });

    test('la mémoire est bornée et garde ce qui vient de servir', () async {
      final voice = speaker();
      for (var i = 0; i < AiSpeaker.maxCached; i++) {
        await voice.speak('Phrase $i', Lang.fr);
      }
      await voice.speak('Phrase 0', Lang.fr);
      await voice.speak('Une de plus', Lang.fr);
      fetched.clear();
      await voice.speak('Phrase 0', Lang.fr);
      expect(fetched, isEmpty);
      await voice.speak('Phrase 1', Lang.fr);
      expect(fetched, ['fr:Phrase 1']);
    });

    test('un texte vide ne fait rien', () async {
      await speaker().speak('  \n ', Lang.fr);
      expect(fetched, isEmpty);
      expect(played, isEmpty);
      expect(device.spoken, isEmpty);
    });

    for (final (name, answer) in [
      ('son reçu', (Completer<Uint8List?> c) => c.complete(Uint8List(1))),
      ('mode démo', (Completer<Uint8List?> c) => c.complete(null)),
      ('panne', (Completer<Uint8List?> c) => c.completeError(Exception('hors ligne'))),
    ]) {
      test('arrêté pendant le chargement, il se tait ensuite : $name', () async {
        final network = Completer<Uint8List?>();
        final voice = speaker(fetch: (_, _) => network.future);
        final speaking = voice.speak('Bonjour', Lang.fr);
        await pumpEventQueue();
        expect(fetched, hasLength(1));
        await voice.stop();
        answer(network);
        await speaking;
        expect(played, isEmpty);
        expect(device.spoken, isEmpty);
      });
    }

    test('une phrase plus récente remplace celle qui charge encore', () async {
      final slow = Completer<Uint8List?>();
      final late = Uint8List.fromList([9]);
      final voice = speaker(fetch: (text, _) => text == 'Un' ? slow.future : Future.value(wav));
      final first = voice.speak('Un', Lang.fr);
      await pumpEventQueue();
      await voice.speak('Deux', Lang.fr);
      slow.complete(late);
      await first;
      expect(played, [wav]);
    });

    test('parle jusqu’au dernier mot, ou jusqu’à l’arrêt', () async {
      final sound = Completer<void>();
      final playing = Completer<void>();
      var ended = false;
      final voice = speaker(
        play: (_) {
          playing.complete();
          return sound.future;
        },
        // speak() also stops whatever came before it: only a stop during playback counts here.
        stop: () async {
          if (playing.isCompleted && !sound.isCompleted) sound.complete();
        },
      );
      final speaking = voice.speak('Bonjour', Lang.fr).then((_) => ended = true);
      await playing.future;
      await pumpEventQueue();
      expect(ended, isFalse);
      await voice.stop();
      await speaking;
      expect(ended, isTrue);
      expect(device.spoken, isEmpty);
    });

    test('la voix du téléphone prend le relais : démo, hors ligne, son illisible', () async {
      await speaker(fetch: (_, _) async => null).speak('Démo', Lang.fr);
      await speaker(fetch: (_, _) => throw Exception('hors ligne')).speak('Hors ligne', Lang.fr);
      await speaker(play: (_) => throw Exception('format')).speak('Illisible', Lang.fr);
      expect(device.spoken, ['Démo', 'Hors ligne', 'Illisible']);
    });

    test('un arrêt qui échoue n’empêche pas de parler', () async {
      await speaker(stop: () => throw Exception('lecteur')).speak('Bonjour', Lang.fr);
      expect(played, [wav]);
    });

    test('un texte trop long est coupé à une fin de phrase ; le téléphone, lui, lit tout', () async {
      final long = '${'Remue bien. ' * 60}Fin.';
      await speaker(fetch: (_, _) async => null).speak(long, Lang.fr);
      final sent = fetched.single.substring(3);
      expect(sent.length, lessThanOrEqualTo(260));
      expect(sent, endsWith('Remue bien.'));
      expect(device.spoken, [long]);
    });

    group('en plusieurs morceaux', () {
      // Each just under the 260-char limit: one more sentence would not fit.
      final one = '${'Remue bien le riz. ' * 13}Un.';
      final two = '${'Ajoute le bouillon. ' * 12}Deux.';
      const three = 'Il te faut 2 oignons.';
      final long = '$one $two $three';
      Uint8List sound(String text) => Uint8List.fromList([
        [one, two, three].indexOf(text),
      ]);

      /// Each sound lasts until the test completes it, or until the player is stopped.
      late List<Completer<void>> sounds;
      setUp(() => sounds = []);

      AiSpeaker reader(Future<Uint8List?> Function(String text) fetch) => speaker(
        fetch: (text, _) => fetch(text),
        play: (bytes) {
          played.add(bytes);
          sounds.add(Completer<void>());
          return sounds.last.future;
        },
        stop: () async {
          if (sounds.isNotEmpty && !sounds.last.isCompleted) sounds.last.complete();
        },
      );

      test('lit tout, dans l’ordre, et charge le suivant pendant la lecture', () async {
        expect(chunksForVoice(long), [one, two, three]);
        final speaking = reader((text) async => sound(text)).speak(long, Lang.fr);
        await pumpEventQueue();
        expect(played, [sound(one)]);
        expect(fetched, ['fr:$one', 'fr:$two']);
        sounds[0].complete();
        await pumpEventQueue();
        expect(played, [sound(one), sound(two)]);
        expect(fetched, ['fr:$one', 'fr:$two', 'fr:$three']);
        sounds[1].complete();
        await pumpEventQueue();
        sounds[2].complete();
        await speaking;
        expect(played, [sound(one), sound(two), sound(three)]);
        expect(fetched, hasLength(3));
        expect(device.spoken, isEmpty);
      });

      test('arrêté pendant un morceau, le suivant ne se joue pas', () async {
        final voice = reader((text) async => sound(text));
        final speaking = voice.speak(long, Lang.fr);
        await pumpEventQueue();
        await voice.stop();
        await speaking;
        expect(played, [sound(one)]);
        expect(fetched, hasLength(2));
        expect(device.spoken, isEmpty);
      });

      for (final (name, answer) in [
        ('son reçu', (Completer<Uint8List?> c) => c.complete(Uint8List(1))),
        ('panne', (Completer<Uint8List?> c) => c.completeError(Exception('hors ligne'))),
      ]) {
        test('arrêté entre deux morceaux, il se tait ensuite : $name', () async {
          final network = Completer<Uint8List?>();
          final voice = reader((text) => text == two ? network.future : Future.value(sound(text)));
          final speaking = voice.speak(long, Lang.fr);
          await pumpEventQueue();
          sounds[0].complete();
          await pumpEventQueue();
          await voice.stop();
          answer(network);
          await speaking;
          expect(played, [sound(one)]);
          expect(device.spoken, isEmpty);
        });
      }

      for (final (name, answer) in [
        ('panne', () => Future<Uint8List?>.error(Exception('hors ligne'))),
        ('pas de son', () => Future<Uint8List?>.value()),
      ]) {
        test('$name au deuxième morceau : le téléphone lit la suite, sans répéter le début', () async {
          final speaking = reader((text) => text == two ? answer() : Future.value(sound(text))).speak(long, Lang.fr);
          // The failure is known long before its turn: it must neither escape nor cut the first piece.
          await pumpEventQueue();
          expect(device.spoken, isEmpty);
          sounds[0].complete();
          await speaking;
          expect(played, [sound(one)]);
          expect(device.spoken, ['$two $three']);
        });
      }
    });

    test('le format suit le son jusqu’au lecteur, même relu de mémoire', () async {
      final formats = <String>[];
      final voice = AiSpeaker(
        fetchAudio: (_, _) async => (bytes: wav, mimeType: 'audio/mpeg'),
        playAudio: (audio) async => formats.add(audio.mimeType),
        stopAudio: () async {},
        fallback: device,
      );
      await voice.speak('Bonjour', Lang.fr);
      await voice.speak('Bonjour', Lang.fr);
      expect(formats, ['audio/mpeg', 'audio/mpeg']);
    });

    test('une fois fermé, plus rien ne se joue', () async {
      final network = Completer<Uint8List?>();
      final voice = speaker(fetch: (_, _) => network.future);
      final speaking = voice.speak('Bonjour', Lang.fr);
      await pumpEventQueue();
      await voice.dispose();
      network.complete(wav);
      await speaking;
      expect(played, isEmpty);
      expect(device.spoken, isEmpty);
    });
  });

  group('textForVoice', () {
    test('sans fin de phrase, coupe entre deux mots ; sans espace, à la limite', () {
      expect(textForVoice('mot ' * 100), hasLength(259));
      expect(textForVoice('a' * 350), hasLength(260));
      expect(textForVoice('a' * 260), hasLength(260));
    });
  });

  group('chunksForVoice', () {
    List<String> words(String text) => text.trim().split(RegExp(r'\s+'));

    test('garde chaque mot, 260 caractères au plus', () {
      for (final text in [
        'Court.',
        'mot ' * 250,
        '${'Remue bien.\n\n' * 60}Il te faut 2 oignons',
        'Ok. ${'mot ' * 150}',
      ]) {
        final chunks = chunksForVoice(text);
        expect(chunks.every((c) => c.isNotEmpty && c.length <= 260), isTrue);
        expect([for (final c in chunks) ...words(c)], words(text));
      }
      expect(chunksForVoice(' \n '), isEmpty);
    });

    test('une phrase qui finit juste à la limite reste entière', () {
      final sentence = '${'a' * 129} ${'b' * 129}.';
      expect(sentence, hasLength(260));
      expect(chunksForVoice('$sentence Fin.'), [sentence, 'Fin.']);
    });

    test('sans espace, rien ne se perd et un emoji reste entier', () {
      final text = '${'a' * 259}🍲${'b' * 350}';
      final chunks = chunksForVoice(text);
      expect(chunks.join(), text);
      expect(chunks.first, 'a' * 259);
      expect(chunks.every((c) => c.length <= 260), isTrue);
    });
  });

  group('spokenAudio', () {
    test('accepte WAV et MP3, avec leur format', () {
      for (final (sent, kept) in [
        ('audio/wav', 'audio/wav'),
        ('audio/mpeg', 'audio/mpeg'),
        ('audio/mp3', 'audio/mp3'),
        ('Audio/MPEG; rate=24000', 'audio/mpeg'),
      ]) {
        final audio = spokenAudio({'audioBase64': 'AQID', 'mimeType': sent});
        expect(audio?.bytes, wav);
        expect(audio?.mimeType, kept);
      }
    });

    test('ni démo, ni format inconnu, ni réponse illisible', () {
      expect(spokenAudio({'audioBase64': null, 'mimeType': null, 'demo': true}), isNull);
      expect(spokenAudio({'audioBase64': '', 'mimeType': 'audio/wav'}), isNull);
      expect(spokenAudio({'audioBase64': 'AQID', 'mimeType': 'audio/ogg'}), isNull);
      expect(spokenAudio('x'), isNull);
    });
  });

  group('bestVoice', () {
    Map<String, String> voice(String name, String locale, String quality, [String? network]) => {
      'name': name,
      'locale': locale,
      'quality': quality,
      'network_required': ?network,
    };

    test('préfère la meilleure voix de la langue exacte', () {
      final voices = [
        voice('Amélie', 'fr-CA', 'default'),
        voice('Amélie+', 'fr-CA', 'enhanced'),
        voice('Amélie++', 'fr_CA', 'premium'),
        voice('Thomas', 'fr-FR', 'premium'),
      ];
      expect(bestVoice(voices, 'fr-CA')?['name'], 'Amélie++');
      expect(bestVoice(voices, 'en-CA'), isNull);
    });

    test('ni voix ordinaire, ni voix qui demande le réseau, ni réponse illisible', () {
      expect(bestVoice([voice('Amélie', 'fr-CA', 'default')], 'fr-CA'), isNull);
      expect(bestVoice([voice('x', 'fr-CA', 'very high', '1')], 'fr-CA'), isNull);
      expect(bestVoice(null, 'fr-CA'), isNull);
      expect(bestVoice(['x', 3], 'fr-CA'), isNull);
    });
  });

  // testWidgets for its clock: the pauses and the 20 minutes pass at once.
  group('ContinuousListening', () {
    late List<(String, bool)> heard;
    late void Function(String words, bool isFinal) burst;
    late bool open;
    late int bursts;

    ContinuousListening dictation() {
      heard = [];
      open = false;
      bursts = 0;
      return ContinuousListening(
        listen: (onBurst) async {
          bursts++;
          open = true;
          burst = onBurst;
        },
        stopListening: () async => open = false,
        isListening: () => open,
        onWords: (words, done) => heard.add((words, done)),
      );
    }

    testWidgets('les morceaux s’ajoutent malgré les pauses, et la fin n’arrive qu’une fois', (tester) async {
      final long = dictation();
      await long.start();
      burst('Je coupe', false);
      burst('Je coupe les oignons', true);
      open = false;
      long
        ..burstEnded()
        ..burstEnded();
      await tester.pump(ContinuousListening.restartDelay);
      expect(bursts, 2);
      burst('puis je les dore', false);
      expect(heard.last, ('Je coupe les oignons puis je les dore', false));
      expect(heard.where((h) => h.$2), isEmpty);

      final stopped = long.stop();
      await tester.pump();
      burst('puis je les fais dorer', true);
      await tester.pump(const Duration(seconds: 1));
      await stopped;
      expect(heard.last, ('Je coupe les oignons puis je les fais dorer', true));
      await tester.pump(const Duration(minutes: 1));
      expect(heard.where((h) => h.$2), hasLength(1));
      expect(bursts, 2);
      expect(open, isFalse);
    });

    testWidgets('un long silence n’arrête rien, et un résultat vide n’efface rien', (tester) async {
      final long = dictation();
      await long.start();
      burst('Le secret, c’est le citron', false);
      burst('', true);
      for (var i = 0; i < 20; i++) {
        open = false;
        long.burstFailed('error_no_match');
        await tester.pump(const Duration(seconds: 6));
      }
      expect(heard.where((h) => h.$2), isEmpty);
      burst('mariné la veille', false);
      expect(heard.last.$1, 'Le secret, c’est le citron mariné la veille');
      final stopped = long.stop();
      await tester.pump(const Duration(seconds: 1));
      await stopped;
      expect(heard.last, ('Le secret, c’est le citron mariné la veille', true));
    });

    testWidgets('des échecs répétés terminent la dictée sans perdre le texte', (tester) async {
      final long = dictation();
      await long.start();
      burst('Vingt minutes', false);
      for (var i = 0; i < ContinuousListening.maxFailures; i++) {
        open = false;
        long.burstFailed('error_network');
        await tester.pump(const Duration(seconds: 3));
      }
      expect(heard.last, ('Vingt minutes', true));
      expect(heard.where((h) => h.$2), hasLength(1));
    });

    testWidgets('un téléphone oublié cesse d’écouter après 20 minutes', (tester) async {
      final long = dictation();
      await long.start();
      burst('Fini', false);
      await tester.pump(ContinuousListening.limit);
      await tester.pump(const Duration(seconds: 1));
      expect(heard.last, ('Fini', true));
      expect(open, isFalse);
    });
  });
}
