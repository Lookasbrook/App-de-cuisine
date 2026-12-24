import '../../profile/domain/food_profile.dart';
import '../../subscription/domain/subscription.dart';

class Roles {
  const Roles({this.admin = false, this.ressource = const []});

  final bool admin;

  /// Ids of the cuisines this account manages.
  final List<String> ressource;

  bool get canOpenRessource => admin || ressource.isNotEmpty;

  /// Dedicated cook account (not an admin): lives in Studio Cuisinière instead of the consumer app.
  bool get isCookOnly => !admin && ressource.isNotEmpty;

  factory Roles.fromMap(Object? value) {
    if (value is! Map) return const Roles();
    final list = value['ressource'];
    return Roles(admin: value['admin'] == true, ressource: list is List ? list.whereType<String>().toList() : const []);
  }
}

class Profile {
  const Profile({
    this.nom = '',
    this.roles = const Roles(),
    this.food = const FoodProfile(),
    this.needsWelcome = false,
    this.subscription = SubscriptionState.free,
  });

  final String nom;
  final Roles roles;
  final FoodProfile food;

  /// Ribo+ as our server knows it. Screens read `subscriptionStateProvider`, which also asks the store.
  final SubscriptionState subscription;

  /// A new account that has not said how it eats yet: the questions come first.
  final bool needsWelcome;

  Profile copyWith({String? nom, FoodProfile? food, bool? needsWelcome}) => Profile(
    nom: nom ?? this.nom,
    roles: roles,
    food: food ?? this.food,
    needsWelcome: needsWelcome ?? this.needsWelcome,
    subscription: subscription,
  );
}

sealed class Session {
  const Session();
}

/// The account or its roles are not known yet.
class SessionLoading extends Session {
  const SessionLoading();
}

class SignedOut extends Session {
  const SignedOut();
}

class SignedIn extends Session {
  const SignedIn(this.uid, this.profile);

  final String uid;
  final Profile profile;
}
