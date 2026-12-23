import '../../../core/json.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../suggestions/domain/suggestion.dart';

/// Something Ribo prepared. It only happens once the person taps it.
enum RiboActionKind {
  buy('ajouter_courses'),
  stock('ajouter_cuisine'),
  finish('retirer_cuisine'),
  exclude('exclure'),
  allergy('allergie'),
  diet('regime'),
  goal('objectif'),

  /// What can stand in for an ingredient, from the checked list. Only shows: there is nothing to confirm.
  swap('remplacer'),
  open('ouvrir');

  const RiboActionKind(this.id);
  final String id;

  /// Acts on a list the person can still correct before confirming.
  bool get hasIds => index <= allergy.index;

  static RiboActionKind? fromId(Object? id) => values.where((k) => k.id == id).firstOrNull;
}

class RiboAction {
  const RiboAction(this.kind, {this.ids = const [], this.value = '', this.unsure = const {}, this.options = const []});

  final RiboActionKind kind;
  final List<String> ids;

  /// Part of [ids] the AI hesitated on: shown, not selected in advance.
  final Set<String> unsure;

  /// For [RiboActionKind.swap]: what can replace the ingredient [value], best first.
  final List<Substitute> options;
  final String value;

  /// Null for an action this version of the app does not know: it is not shown.
  static RiboAction? fromMap(Map<String, dynamic> map) {
    final kind = RiboActionKind.fromId(map['type']);
    if (kind == null) return null;
    final action = RiboAction(
      kind,
      ids: readStrings(map['ids']),
      value: readString(map['valeur']),
      options: [
        for (final o in readMaps(map['options']))
          Substitute(
            readString(o['ingredientId']),
            readEnum(SubstituteLevel.values, (l) => l.id, o['niveau'], SubstituteLevel.fallback),
          ),
      ],
    );
    if (kind == RiboActionKind.swap && action.options.isEmpty) return null;
    return (kind.hasIds ? action.ids.isEmpty : action.value.isEmpty) ? null : action;
  }
}

class RiboReply {
  /// The same answer, with what the person changed or what no longer holds.
  RiboReply copyWith({List<DishSuggestion>? dishes, List<RiboAction>? actions}) => RiboReply(
    message: message,
    notice: notice,
    dishes: dishes ?? this.dishes,
    actions: actions ?? this.actions,
    suggestions: suggestions,
    demo: demo,
    fromPhoto: fromPhoto,
  );

  const RiboReply({
    required this.message,
    this.notice = '',
    this.dishes = const [],
    this.actions = const [],
    this.suggestions = const [],
    this.demo = false,
    this.fromPhoto = false,
  });

  final String message;

  /// What was left out because of the person's profile. Only shown: the history sent back never carries it.
  final String notice;
  final List<DishSuggestion> dishes;
  final List<RiboAction> actions;
  final List<String> suggestions;

  /// Answered by the rules of the development project, not by the real assistant.
  final bool demo;

  /// Its « ranger » action lists what a photo showed: « avec ça » means those ingredients.
  final bool fromPhoto;

  List<String> get seen => fromPhoto
      ? [
          for (final a in actions)
            if (a.kind == RiboActionKind.stock) ...a.ids.where((id) => !a.unsure.contains(id)),
        ]
      : const [];

  factory RiboReply.fromMap(Map<String, dynamic> map) => RiboReply(
    message: readString(map['message']),
    notice: readString(map['avis']),
    dishes: [for (final d in readMaps(map['plats'])) DishSuggestion.fromMap(d)],
    actions: [for (final a in readMaps(map['actions'])) ?RiboAction.fromMap(a)],
    suggestions: readStrings(map['suggestions']),
    demo: map['demo'] == true,
  );
}

/// One bubble. [reply] is null for what the person said.
class RiboMessage {
  const RiboMessage.mine(this.text, {this.photo}) : reply = null;
  RiboMessage.ribo(RiboReply this.reply) : text = reply.message, photo = null;

  final String text;
  final List<int>? photo;
  final RiboReply? reply;
}
