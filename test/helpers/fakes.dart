import 'package:app_cuisine/features/admin/data/admin_repository.dart';
import 'package:app_cuisine/features/admin/domain/admin_dashboard.dart';
import 'package:app_cuisine/core/timer_alarms.dart';
import 'package:app_cuisine/features/cook_mode/data/cooking_store.dart';

import 'dart:async';

import 'package:app_cuisine/core/reminders.dart';
import 'package:app_cuisine/features/lists/data/lists_repository.dart';
import 'package:app_cuisine/features/lists/domain/shopping_item.dart';
import 'package:app_cuisine/features/profile/domain/food_profile.dart';

import 'package:app_cuisine/features/usage/data/usage_repository.dart';
import 'package:app_cuisine/features/usage/domain/usage.dart';

import 'dart:convert';
import 'dart:io';

import 'package:app_cuisine/app/app.dart';
import 'package:app_cuisine/core/analytics/analytics.dart';
import 'package:app_cuisine/core/screen_awake.dart';
import 'package:app_cuisine/core/voice.dart';
import 'package:app_cuisine/features/agent/data/agent_repository.dart';
import 'package:app_cuisine/app/l10n/lang.dart';
import 'package:app_cuisine/features/auth/auth_providers.dart';
import 'package:app_cuisine/features/auth/domain/auth_repository.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/contribute/data/application_repository.dart';
import 'package:app_cuisine/features/contribute/domain/application.dart';
import 'package:app_cuisine/features/ribo/data/ribo_repository.dart';
import 'package:app_cuisine/features/ribo/domain/ribo_message.dart';
import 'package:app_cuisine/features/report/data/report_repository.dart';
import 'package:app_cuisine/features/cuisine_choice/data/cuisine_repository.dart';
import 'package:app_cuisine/features/cuisine_choice/domain/cuisine.dart';
import 'package:app_cuisine/features/ingredients/data/ingredient_repository.dart';
import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/data/kitchen_repository.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/stores/data/location.dart';
import 'package:app_cuisine/features/stores/data/store_repository.dart';
import 'package:app_cuisine/features/stores/domain/store.dart';
import 'package:app_cuisine/features/suggestions/data/suggestion_repository.dart';
import 'package:app_cuisine/features/suggestions/domain/suggestion.dart';
import 'package:app_cuisine/features/recipe/data/recipe_repository.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_cuisine/app/router.dart';
import 'package:app_cuisine/features/onboarding/data/intro_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FakeAnalytics implements Analytics {
  final events = <String>[];
  final parameters = <String, Map<String, Object>>{};

  @override
  void log(String event, [Map<String, Object> parameters = const {}]) {
    events.add(event);
    this.parameters[event] = parameters;
  }
}

class FakeUsage implements UsageRepository {
  final added = <Map<Section, SectionUse>>[];
  List<DayUse> days = [];
  final forgotten = <String>[];

  @override
  Future<void> add(String uid, DateTime day, Map<Section, SectionUse> uses) async => added.add(uses);
  @override
  Future<List<DayUse>> between(DateTime first, DateTime last) async => days;
  @override
  Future<void> forget(String uid) async => forgotten.add(uid);
}

class FakeAuth implements AuthRepository {
  FakeAuth({this._uid, this._profile = const Profile()});

  String? _uid;
  Profile _profile;
  final _uids = StreamController<String?>.broadcast();
  final _profiles = StreamController<Profile>.broadcast();

  /// When set, the profile never arrives until completed.
  Completer<void>? profileGate;
  Object? nextError;
  final calls = <String>[];

  Profile get currentProfile => _profile;

  void setProfile(Profile profile) {
    _profile = profile;
    _profiles.add(profile);
  }

  @override
  Stream<String?> watchUid() async* {
    yield _uid;
    yield* _uids.stream;
  }

  @override
  Stream<Profile> watchProfile(String uid) async* {
    await profileGate?.future;
    yield _profile;
    yield* _profiles.stream;
  }

  Future<void> _enter(String call) async {
    calls.add(call);
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    _uid = 'u1';
    _uids.add(_uid);
  }

  @override
  Future<void> signIn(String email, String password) => _enter('signIn $email');
  @override
  Future<void> signUp(String email, String password) => _enter('signUp $email');
  @override
  Future<void> signInWithGoogle() => _enter('google');
  @override
  Future<void> signInWithApple() => _enter('apple');
  @override
  Future<void> sendPasswordReset(String email) async => calls.add('reset $email');
  @override
  Future<void> updateName(String uid, String name) async => setProfile(_profile.copyWith(nom: name));
  @override
  Future<void> updateFoodProfile(String uid, FoodProfile profile) async {
    final food = profile.writable;
    calls.add('food');
    setProfile(_profile.copyWith(food: food, needsWelcome: false));
  }

  @override
  Future<void> signOut() async => _uids.add(_uid = null);
  @override
  Future<void> deleteAccount() async {
    calls.add('deleteAccount');
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    await signOut();
  }
}

Widget testApp({
  required FakeAuth auth,
  FakeAnalytics? analytics,
  FakeRecipes? recipes,
  FakeCuisines? cuisines,
  FakeKitchen? kitchen,
  FakeSuggestions? suggestions,
  FakeReports? reports,
  FakeApplications? applications,
  FakeScreenAwake? screenAwake,
  FakeAgent? agent,
  FakeRibo? ribo,
  FakeSpeaker? speaker,
  FakeDictation? dictation,
  FakeLists? lists,
  FakeReminders? reminders,
  FakeTimerAlarms? timerAlarms,
  CookingStore? cooking,
  FakeUsage? usage,
  FakeAdmin? admin,
  FakeLocation? location,
  FakeStores? stores,
  FakeMaps? maps,
  Lang? lang = Lang.fr,
  bool introSeen = true,
  List<Override> overrides = const [],
}) => ProviderScope(
  retry: (_, _) => null,
  overrides: [
    authRepositoryProvider.overrideWithValue(auth),
    analyticsProvider.overrideWithValue(analytics ?? FakeAnalytics()),
    recipeRepositoryProvider.overrideWithValue(recipes ?? FakeRecipes()),
    cuisineRepositoryProvider.overrideWithValue(cuisines ?? FakeCuisines()),
    ingredientRepositoryProvider.overrideWithValue(FakeIngredients()),
    kitchenRepositoryProvider.overrideWithValue(kitchen ?? FakeKitchen()),
    suggestionRepositoryProvider.overrideWithValue(suggestions ?? FakeSuggestions()),
    reportRepositoryProvider.overrideWithValue(reports ?? FakeReports()),
    applicationRepositoryProvider.overrideWithValue(applications ?? FakeApplications()),
    screenAwakeProvider.overrideWithValue(screenAwake ?? FakeScreenAwake()),
    agentRepositoryProvider.overrideWithValue(agent ?? FakeAgent()),
    riboRepositoryProvider.overrideWithValue(ribo ?? FakeRibo()),
    speakerProvider.overrideWithValue(speaker ?? FakeSpeaker()),
    dictationProvider.overrideWithValue(dictation ?? FakeDictation()),
    listsRepositoryProvider.overrideWithValue(lists ?? FakeLists()),
    timerAlarmsProvider.overrideWithValue(timerAlarms ?? FakeTimerAlarms()),
    cookingStoreProvider.overrideWithValue(cooking ?? MemoryCookingStore()),
    remindersProvider.overrideWithValue(reminders ?? FakeReminders()),
    usageRepositoryProvider.overrideWithValue(usage ?? FakeUsage()),
    adminRepositoryProvider.overrideWithValue(admin ?? FakeAdmin()),
    phoneLocationProvider.overrideWithValue(location ?? FakeLocation()),
    storeRepositoryProvider.overrideWithValue(stores ?? FakeStores()),
    mapsAppProvider.overrideWithValue(maps ?? FakeMaps()),
    languageStoreProvider.overrideWithValue(MemoryLanguageStore()..preset(lang)),
    introStoreProvider.overrideWithValue(MemoryIntroStore(seen: introSeen)),
    ...overrides,
  ],
  child: const App(),
);

class FakeRecipes implements RecipeRepository {
  FakeRecipes([List<Recipe> recipes = const []]) : recipes = {for (final r in recipes) r.id: r};

  final Map<String, Recipe> recipes;
  final _changes = StreamController<void>.broadcast();
  Object? nextError;
  Signature? lastSignature;

  void put(Recipe recipe) {
    recipes[recipe.id] = recipe;
    _changes.add(null);
  }

  void remove(String id) {
    recipes.remove(id);
    _changes.add(null);
  }

  Stream<T> _watch<T>(T Function() read) async* {
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Stream<Recipe?> watch(String id) => _watch(() => recipes[id]);

  @override
  Stream<List<Recipe>> watchCuisine(String cuisineId) => _watch(
    () => [
      for (final r in recipes.values)
        if (r.cuisineId == cuisineId) r,
    ],
  );

  @override
  Stream<List<Recipe>> watchValidated(String cuisineId) => _watch(
    () => [
      for (final r in recipes.values)
        if (r.cuisineId == cuisineId && r.validee) r,
    ],
  );

  @override
  Future<Recipe> save(Recipe recipe, {Signature? signature}) async {
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    lastSignature = signature;
    final saved = Recipe.fromMap(recipe.id.isEmpty ? 'new-${recipes.length}' : recipe.id, {
      ...recipe.contentToMap(),
      'statut': signature == null ? 'brouillon' : 'validee',
      'validee_par_nom': signature?.nom,
      'version': recipe.version + 1,
    });
    put(saved);
    return saved;
  }
}

class FakeIngredients implements IngredientRepository {
  @override
  Stream<List<Ingredient>> watchAll() =>
      Stream.value([for (final i in readSeed('ingredients')) Ingredient.fromMap(i['id'] as String, i)]);
}

class FakeCuisines implements CuisineRepository {
  FakeCuisines([
    this.cuisines = const [
      Cuisine(id: 'quebec', nom: 'Québec', drapeau: '⚜️'),
      Cuisine(id: 'senegal', nom: 'Sénégal', drapeau: '🇸🇳'),
    ],
  ]);

  final List<Cuisine> cuisines;

  @override
  Stream<List<Cuisine>> watchAll() => Stream.value(cuisines);
}

List<Map<String, dynamic>> readSeed(String name) =>
    (jsonDecode(File('seed/$name.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();

List<Recipe> seedRecipes() => [for (final r in readSeed('recettes')) Recipe.fromMap(r['id'] as String, r)];

/// Opens [location] in the app under test.
Future<void> open(WidgetTester tester, String location) async {
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(location);
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.pumpAndSettle();
  final finder = find.text(text);
  if (finder.hitTestable().evaluate().isEmpty) {
    // In the middle: at an edge, a bar can lie over it.
    await Scrollable.ensureVisible(finder.evaluate().first, alignment: 0.5);
    await tester.pumpAndSettle();
  }
  final reachable = finder.hitTestable();
  if (reachable.evaluate().isNotEmpty) {
    await tester.tap(reachable.first);
  } else {
    // Words over a photo: the ink of the whole tile lies on top of them and takes the tap.
    final tile = find.ancestor(of: finder.first, matching: find.byType(Stack)).first;
    await tester.tap(find.descendant(of: tile, matching: find.byType(InkWell)).hitTestable().last);
  }
  await tester.pumpAndSettle();
}

class FakeKitchen implements KitchenRepository {
  FakeKitchen({this.config, Map<String, PantryItem> articles = const {}}) : articles = {...articles};

  KitchenConfig? config;
  final Map<String, PantryItem> articles;
  final _changes = StreamController<void>.broadcast();
  Object? nextWriteError;
  int writes = 0;

  void _write() {
    if (nextWriteError case final error?) {
      nextWriteError = null;
      throw error;
    }
    writes++;
  }

  @override
  Stream<KitchenConfig?> watchConfig(String uid) async* {
    yield config;
    yield* _changes.stream.map((_) => config);
  }

  @override
  Stream<Map<String, PantryItem>> watchArticles(String uid) async* {
    yield {...articles};
    yield* _changes.stream.map((_) => {...articles});
  }

  @override
  Stream<List<Appliance>> watchCatalogue() =>
      Stream.value([for (final a in readSeed('appareils')) Appliance.fromMap(a['id'] as String, a)]);

  @override
  Future<void> saveConfig(String uid, KitchenConfig config) async {
    _write();
    this.config = config;
    _changes.add(null);
  }

  @override
  Future<void> updateArticles(
    String uid, {
    Map<String, PantryItem> set = const {},
    Iterable<String> remove = const [],
  }) async {
    _write();
    articles.addAll(set);
    remove.toList().forEach(articles.remove);
    _changes.add(null);
  }
}

class FakeSuggestions implements SuggestionRepository {
  FakeSuggestions([this.result = const Suggestions(plats: [])]);

  Suggestions result;
  Object? nextError;
  final asked = <String?>[];

  @override
  Future<Suggestions> suggest(String? cuisineId) async {
    asked.add(cuisineId);
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    return result;
  }
}

class FakeReports implements ReportRepository {
  final byCuisine = <String, List<Report>>{};
  final _changes = StreamController<void>.broadcast();
  Object? nextError;

  @override
  Future<void> send(String uid, Recipe recipe, {required String message, int? etape}) async {
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    final list = byCuisine.putIfAbsent(recipe.cuisineId, () => []);
    list.add(
      Report(id: 's${list.length}', recetteId: recipe.id, recetteTitre: recipe.titre, message: message, etape: etape),
    );
    _changes.add(null);
  }

  @override
  Stream<List<Report>> watchCuisine(String cuisineId) async* {
    yield [...?byCuisine[cuisineId]];
    yield* _changes.stream.map((_) => [...?byCuisine[cuisineId]]);
  }

  @override
  Future<void> setResolved(String id, {required bool resolved}) async {
    for (final list in byCuisine.values) {
      for (final (i, r) in list.indexed) {
        if (r.id != id) continue;
        list[i] = Report(
          id: id,
          recetteId: r.recetteId,
          recetteTitre: r.recetteTitre,
          message: r.message,
          etape: r.etape,
          resolu: resolved,
        );
      }
    }
    _changes.add(null);
  }
}

class FakeAdmin implements AdminRepository {
  FakeAdmin([this.board = const AdminDashboard()]);

  AdminDashboard board;
  Object? error;
  final changes = <({bool? agentActif, int? plafond})>[];

  @override
  Future<AdminDashboard> load() async {
    if (error != null) throw error!;
    return board;
  }

  @override
  Future<AiState> setAgent({bool? agentActif, int? plafondIaParJour}) async {
    changes.add((agentActif: agentActif, plafond: plafondIaParJour));
    final ia = board.ia;
    final next = AiState(
      agentActif: agentActif ?? ia.agentActif,
      plafondIaParJour: plafondIaParJour ?? ia.plafondIaParJour,
      aujourdhui: ia.aujourdhui,
      hier: ia.hier,
    );
    board = AdminDashboard(
      candidatures: board.candidatures,
      signalements: board.signalements,
      validees: board.validees,
      brouillons: board.brouillons,
      comptes: board.comptes,
      ia: next,
      cuisines: board.cuisines,
      journal: board.journal,
    );
    return next;
  }

  final visibility = <String, bool>{};
  final added = <(String, String)>[];
  final removed = <(String, String)>[];

  @override
  Future<void> setCuisineVisible(String cuisineId, {required bool visible}) async => visibility[cuisineId] = visible;

  @override
  Future<void> addCook(String cuisineId, String email) async => added.add((cuisineId, email));

  @override
  Future<void> removeCook(String cuisineId, String uid) async => removed.add((cuisineId, uid));
}

class FakeApplications implements ApplicationRepository {
  FakeApplications([List<Application> pending = const []]) : pending = [...pending];

  final List<Application> pending;
  Application? mine;
  final accepted = <String, CuisineTarget>{};
  final refused = <String>[];
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<Application?> watchMine(String uid) async* {
    yield mine;
    yield* _changes.stream.map((_) => mine);
  }

  @override
  Future<void> send(String uid, Application application) async {
    mine = application;
    _changes.add(null);
  }

  @override
  Stream<List<Application>> watchPending() async* {
    yield [...pending];
    yield* _changes.stream.map((_) => [...pending]);
  }

  void _treat(String uid) {
    pending.removeWhere((a) => a.uid == uid);
    _changes.add(null);
  }

  @override
  Future<void> accept(String uid, CuisineTarget target) async {
    accepted[uid] = target;
    _treat(uid);
  }

  @override
  Future<void> refuse(String uid) async {
    refused.add(uid);
    _treat(uid);
  }
}

/// Records whether the screen is asked to stay on.
class FakeScreenAwake implements ScreenAwake {
  final calls = <bool>[];
  bool get on => calls.isNotEmpty && calls.last;

  @override
  Future<void> keepOn(bool on) async => calls.add(on);
}

class FakeSpeaker implements Speaker {
  final spoken = <String>[];
  int stops = 0;

  @override
  Future<void> speak(String text, Lang lang) async => spoken.add(text);
  @override
  Future<void> stop() async => stops++;
}

/// [say] plays the words the person would speak, as the recognizer reports them.
class FakeDictation implements Dictation {
  FakeDictation({this.available = true});

  final bool available;
  void Function(String words, bool done)? _onWords;
  bool listening = false;

  void say(String words, {bool done = true}) {
    _onWords?.call(words, done);
    if (done) listening = false;
  }

  @override
  Future<bool> start({required Lang lang, required void Function(String words, bool done) onWords}) async {
    if (!available) return false;
    _onWords = onWords;
    return listening = true;
  }

  @override
  Future<void> stop() async => listening = false;
}

class FakeAgent implements AgentRepository {
  FakeAgent({List<AgentQuestion> pending = const []}) : pending = [...pending];

  final List<AgentQuestion> pending;
  final asked = <({String recipeId, int? step, String question})>[];
  int? lastServings;
  int lastPrevious = 0;
  final ratings = <({String id, bool right, String? correction})>[];
  AgentAnswer nextAnswer = const AgentAnswer(questionId: 'q1', reponse: 'Six citrons verts.', etape: 0);
  Object? nextError;
  final _changes = StreamController<void>.broadcast();

  @override
  Future<AgentAnswer> ask({
    required String recipeId,
    required int? step,
    required String question,
    required Lang lang,
    int? servings,
    List<({String question, String answer})> previous = const [],
  }) async {
    lastServings = servings;
    lastPrevious = previous.length;
    asked.add((recipeId: recipeId, step: step, question: question));
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    return nextAnswer;
  }

  @override
  Stream<List<AgentQuestion>> watchPending(String cuisineId) async* {
    yield [...pending];
    yield* _changes.stream.map((_) => [...pending]);
  }

  @override
  Future<void> rate(String questionId, {required bool right, String? correction}) async {
    ratings.add((id: questionId, right: right, correction: correction));
    pending.removeWhere((q) => q.id == questionId);
    _changes.add(null);
  }
}

class FakeLocation implements PhoneLocation {
  FakeLocation({this.now = LocationAccess.ask, this.answer = LocationAccess.granted, this.fails = false});

  LocationAccess now;
  LocationAccess answer;
  bool fails;
  int asked = 0;
  int settings = 0;

  @override
  Future<LocationAccess> access() async => now;

  @override
  Future<LocationAccess> request() async {
    asked++;
    return now = answer;
  }

  @override
  Future<Position> current() async => fails ? throw TimeoutException('gps') : (lat: 45.523456, lng: -73.581234);

  @override
  Future<void> openSettings() async => settings++;
}

class FakeStores implements StoreRepository {
  FakeStores([this.stores = const []]);

  final List<Store> stores;
  Object? nextError;
  final asked = <Position>[];

  @override
  Future<List<Store>> near(Position position) async {
    asked.add(position);
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    return [...stores];
  }
}

class FakeMaps implements MapsApp {
  final opened = <String>[];

  @override
  Future<bool> directions(Store store) async {
    opened.add('vers ${store.name}');
    return true;
  }

  @override
  Future<bool> search(String words) async {
    opened.add('cherche $words');
    return true;
  }
}

class FakeLists implements ListsRepository {
  FakeLists({Map<String, ShoppingItem> shopping = const {}, List<String> favourites = const []})
    : shopping = {...shopping},
      favourites = [...favourites];

  final Map<String, ShoppingItem> shopping;
  final List<String> favourites;
  final wishes = <String>[];
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<Map<String, ShoppingItem>> watchShopping(String uid) async* {
    yield {...shopping};
    yield* _changes.stream.map((_) => {...shopping});
  }

  @override
  Future<void> updateShopping(
    String uid, {
    Map<String, ShoppingItem> set = const {},
    Iterable<String> remove = const [],
  }) async {
    shopping
      ..addAll(set)
      ..removeWhere((id, _) => remove.contains(id));
    _changes.add(null);
  }

  @override
  Stream<List<String>> watchFavourites(String uid) async* {
    yield [...favourites];
    yield* _changes.stream.map((_) => [...favourites]);
  }

  @override
  Future<void> setFavourite(String uid, String recipeId, bool favourite) async {
    favourites.remove(recipeId);
    if (favourite) favourites.add(recipeId);
    _changes.add(null);
  }

  @override
  Stream<List<String>> watchWishes(String uid) async* {
    yield [...wishes];
    yield* _changes.stream.map((_) => [...wishes]);
  }

  @override
  Future<void> setWish(String uid, String dishId, bool wanted) async {
    wishes.remove(dishId);
    if (wanted) wishes.add(dishId);
    _changes.add(null);
  }
}

class FakeReminders implements Reminders {
  final calls = <String>[];
  bool grant = true;

  @override
  Future<bool> requestPermission() async {
    calls.add('permission');
    return grant;
  }

  @override
  Future<void> scheduleDaily({required TimeOfDay time, required String title, required String body}) async =>
      calls.add('daily ${time.hour}:${time.minute} $body');

  @override
  Future<void> cancelDaily() async => calls.add('cancel');

  @override
  Future<void> scheduleExpiry(List<ExpiryAlert> alerts) async => calls.add('expiry ${alerts.length}');
}

class FakeTimerAlarms implements TimerAlarms {
  FakeTimerAlarms({this.allowed = true, this.rings = false});

  final bool allowed;

  /// The phone rings by itself, as Android does.
  final bool rings;
  int asked = 0;
  List<TimerAlarm> scheduled = const [];

  @override
  Future<bool> requestPermission() async {
    asked++;
    return allowed;
  }

  @override
  Future<bool> sync(List<TimerAlarm> timers, {required String stop}) async {
    scheduled = timers;
    return rings;
  }
}

class FakeRibo implements RiboRepository {
  RiboReply next = const RiboReply(message: 'Bonjour !');
  Object? nextError;
  final asked = <({String message, int history})>[];

  @override
  Future<RiboReply> ask(String message, {required List<RiboMessage> history, required Lang lang}) async {
    asked.add((message: message, history: history.length));
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    return next;
  }

  @override
  Future<void> wake() async {}
}
