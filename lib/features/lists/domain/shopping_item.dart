/// One line of the shopping list. [recetteId] says which dish it was added for.
class ShoppingItem {
  const ShoppingItem({this.done = false, this.recetteId});

  final bool done;
  final String? recetteId;

  factory ShoppingItem.fromMap(Map<String, dynamic> map) => ShoppingItem(
    done: map['fait'] == true,
    recetteId: map['recetteId'] is String ? map['recetteId'] as String : null,
  );

  Map<String, Object?> toMap() => {'fait': done, 'recetteId': recetteId};
}
