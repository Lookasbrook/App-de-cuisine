import 'dart:convert';

import '../../../core/json.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../kitchen/domain/kitchen.dart';

typedef AssistantChoice = ({String id, String label});

/// One question of the assistant. The state travels with it: the server remembers nothing.
class AssistantTurn {
  const AssistantTurn({
    required this.step,
    required this.message,
    this.choices = const [],
    this.preselection = const [],
    this.multiple = false,
    this.allowsText = true,
    this.allowsPhoto = false,
    this.installation = const {},
    this.proposedAppliance,
  });

  final String step;
  final String message;
  final List<AssistantChoice> choices;
  final List<String> preselection;
  final bool multiple;
  final bool allowsText;
  final bool allowsPhoto;
  final Map<String, dynamic> installation;
  final Map<String, dynamic>? proposedAppliance;

  factory AssistantTurn.fromMap(Map<String, dynamic> map) => AssistantTurn(
    step: readString(map['etape']),
    message: readString(map['message']),
    choices: [for (final c in readMaps(map['choix'])) (id: readString(c['id']), label: readString(c['libelle']))],
    preselection: readStrings(map['preselection']),
    multiple: map['multiple'] == true,
    allowsText: map['texteLibre'] == true,
    allowsPhoto: map['photoPermise'] == true,
    installation: Map<String, dynamic>.from(map['installation'] as Map? ?? const {}),
    proposedAppliance: map['appareilPropose'] is Map ? Map<String, dynamic>.from(map['appareilPropose'] as Map) : null,
  );
}

class AssistantAnswer {
  const AssistantAnswer({this.choices = const [], this.text, this.photo});

  final List<String> choices;
  final String? text;

  /// Sent with the answer itself, never stored.
  final List<int>? photo;

  Map<String, Object?> toMap() => {
    'choix': choices,
    'texte': text,
    'image': photo == null ? null : base64Encode(photo!),
  };
}

Map<String, Object?> installationFrom(KitchenConfig? config) => config == null
    ? const {}
    : {
        'typeCuisine': config.typeCuisine,
        'equipement': config.equipement,
        'appareilsPerso': [for (final a in config.appareilsPerso) a.toMap()],
        'zones': [for (final z in config.zones) z.id],
      };

KitchenConfig configFrom(Map<String, dynamic> installation) => KitchenConfig(
  typeCuisine: readString(installation['typeCuisine'], 'studio'),
  equipement: readStrings(installation['equipement']),
  appareilsPerso: [for (final a in readMaps(installation['appareilsPerso'])) Appliance.fromMap(readString(a['id']), a)],
  zones: {Zone.fridge, Zone.pantry, for (final id in readStrings(installation['zones'])) Zone.parse(id)},
);
