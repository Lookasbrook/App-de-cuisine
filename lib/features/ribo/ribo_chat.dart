import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n/lang.dart';
import '../../core/analytics/analytics.dart';
import '../../core/failure.dart';
import '../auth/auth_providers.dart';
import '../capture/data/photo_repository.dart';
import '../capture/ui/photo_screen.dart' show troubleFailure;
import '../ingredients/data/ingredient_repository.dart';
import '../kitchen/data/kitchen_repository.dart';
import '../kitchen/domain/kitchen.dart';
import '../lists/data/lists_repository.dart';
import '../lists/domain/shopping_item.dart';
import '../profile/domain/food_profile.dart';
import '../profile/profile_providers.dart';
import '../suggestions/data/suggestion_repository.dart';
import 'data/ribo_repository.dart';
import 'domain/ribo_message.dart';

@immutable
class RiboChatState {
  const RiboChatState({this.messages = const [], this.busy = false, this.looking = false, this.failure, this.retry});

  final List<RiboMessage> messages;
  final bool busy;

  /// Busy with a photo rather than with words.
  final bool looking;
  final Failure? failure;

  /// The message to send again after a failure.
  final String? retry;
}

/// The conversation with Ribo. Kept in memory while the app is open, never written anywhere, and gone with the account.
class RiboChat extends Notifier<RiboChatState> {
  @override
  RiboChatState build() {
    ref.watch(currentUidProvider);
    return const RiboChatState();
  }

  Future<void> send(String text, Lang lang) async {
    final message = text.trim();
    if (message.isEmpty || state.busy) return;
    final uid = ref.read(currentUidProvider);
    // A retry follows the person's own bubble: do not show it twice.
    final again = state.retry == message;
    final history = again ? state.messages.sublist(0, state.messages.length - 1) : state.messages;
    final messages = [...history, RiboMessage.mine(message)];
    state = RiboChatState(messages: messages, busy: true);
    // Never the words: only that a message was sent.
    ref.read(analyticsProvider).log('ribo_message', {'longueur': message.length});
    try {
      final reply = await ref.read(riboRepositoryProvider).ask(message, history: history, lang: lang);
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      ref.read(analyticsProvider).log('ribo_reponse', {'plats': reply.dishes.length, 'actions': reply.actions.length});
      state = RiboChatState(messages: [...messages, RiboMessage.ribo(reply)]);
    } catch (error) {
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      final failure = Failure.from(error);
      ref.read(analyticsProvider).log('ribo_echec', {'raison': failure.reason});
      state = RiboChatState(messages: messages, failure: failure, retry: message);
    }
  }

  Future<void> photo({required bool camera, required Lang lang}) async {
    if (state.busy) return;
    final uid = ref.read(currentUidProvider);
    final analytics = ref.read(analyticsProvider);
    final photos = ref.read(photoRepositoryProvider);
    var messages = state.messages;
    try {
      final photo = await photos.pick(camera: camera);
      if (photo == null || !ref.mounted || ref.read(currentUidProvider) != uid || state.busy) return;
      // Read again: an answer may have arrived while the camera was open.
      final before = state.messages;
      analytics.log('photo_prise', {'source': camera ? 'appareil' : 'galerie'});
      messages = [...before, RiboMessage.mine('', photo: photo.bytes)];
      state = RiboChatState(messages: messages, busy: true, looking: true);
      final detection = await photos.analyse(photo);
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      analytics.log('photo_analysee', {
        'nb': detection.ingredientIds.length,
        'doutes': detection.unsure.length,
        'ignores': detection.ignored,
      });
      if (detection.isEmpty && detection.trouble != null) throw troubleFailure(detection.trouble!);
      final found = [...detection.ingredientIds, ...detection.unsure];
      state = RiboChatState(
        messages: [
          ...messages,
          RiboMessage.ribo(
            RiboReply(
              demo: detection.demo,
              fromPhoto: true,
              message: detection.demo
                  ? lang.t(
                      'Voici un exemple : en mode démonstration, ta photo n’est pas encore lue. Retire ce que tu n’as pas.',
                      'Here’s an example: in demo mode your photo isn’t read yet. Remove what you don’t have.',
                    )
                  : found.isEmpty
                  ? lang.t(
                      'Aucun aliment reconnu. Rapproche-toi un peu, ou écris ce que tu as.',
                      'No food recognised. Get a bit closer, or type what you have.',
                    )
                  : detection.unsure.isNotEmpty
                  ? lang.t(
                      'Voici ce que l’IA a reconnu. Elle hésite sur ce qui n’est pas sélectionné : touche-le si tu l’as.',
                      'Here’s what the AI spotted. It isn’t sure about what’s not selected: tap it if you have it.',
                    )
                  : lang.t(
                      'Voici ce que l’IA a reconnu. Retire ce qui est faux, puis confirme.',
                      'Here’s what the AI spotted. Remove what’s wrong, then confirm.',
                    ),
              actions: [
                if (found.isNotEmpty) RiboAction(RiboActionKind.stock, ids: found, unsure: detection.unsure.toSet()),
              ],
              suggestions: [if (found.isNotEmpty) lang.t('Que cuisiner avec ça ?', 'What can I cook with this?')],
            ),
          ),
        ],
      );
    } catch (error) {
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      final failure = Failure.from(error);
      analytics.log('photo_echouee', {'raison': failure.reason});
      state = RiboChatState(messages: messages, failure: failure);
    }
  }

  /// Does what the person just confirmed. [ids] is what is left of the list after their corrections.
  Future<void> apply(RiboAction action, List<String> ids) async {
    final uid = ref.read(currentUidProvider);
    final food = ref.read(foodProfileProvider);
    Future<void> save(FoodProfile next) => ref.read(authRepositoryProvider).updateFoodProfile(uid, next);
    switch (action.kind) {
      case RiboActionKind.buy:
        final listed = ref.read(shoppingProvider).value ?? const {};
        await ref
            .read(listsRepositoryProvider)
            .updateShopping(uid, set: {for (final id in ids) id: ShoppingItem(recetteId: listed[id]?.recetteId)});
      case RiboActionKind.stock:
        final byId = await ref.read(ingredientsProvider.future).then((list) => {for (final i in list) i.id: i});
        final owned = ref.read(kitchenProvider).value?.articles ?? const {};
        await ref
            .read(kitchenRepositoryProvider)
            .updateArticles(
              uid,
              // Something already there keeps its place and its expiry date.
              set: {
                for (final id in ids)
                  if (byId[id] case final ingredient? when !owned.containsKey(id))
                    id: PantryItem(zone: ingredient.zone),
              },
            );
      case RiboActionKind.finish:
        await ref.read(kitchenRepositoryProvider).updateArticles(uid, remove: ids);
      case RiboActionKind.exclude:
        await save(food.copyWith(excluded: {...food.excluded, ...ids}));
      case RiboActionKind.allergy:
        // Only ever added here: removing an allergy is done in the profile, on purpose.
        await save(food.copyWith(allergies: {...food.allergies, ...ids.map(Allergen.fromId).nonNulls}));
      case RiboActionKind.diet:
        await save(food.copyWith(diet: Diet.fromId(action.value)));
      case RiboActionKind.goal:
        await save(food.copyWith(goal: Goal.fromId(action.value)));
      case RiboActionKind.open || RiboActionKind.swap:
        break;
    }
    _afterwards(action, ids);
    ref.read(analyticsProvider).log('ribo_action', {'type': action.kind.id, 'nb': ids.length});
    // The server has the change now: suggestions made before it are out of date, and maybe unsafe.
    ref.invalidate(suggestionsProvider);
  }

  /// Keeps the thread true: the list as the person corrected it, and no dish chosen before a new allergy or diet.
  void _afterwards(RiboAction action, List<String> ids) {
    if (!ref.mounted) return;
    final stale = switch (action.kind) {
      RiboActionKind.allergy || RiboActionKind.diet || RiboActionKind.exclude => true,
      _ => false,
    };
    state = RiboChatState(
      messages: [
        for (final m in state.messages)
          if (m.reply case final reply?)
            RiboMessage.ribo(
              reply.copyWith(
                dishes: stale ? const [] : null,
                actions: [
                  for (final a in reply.actions)
                    // Chosen for the profile as it was: a dish to open or a substitute no longer holds either.
                    if (!stale || (a.kind != RiboActionKind.swap && !a.value.startsWith('cuisiner:')))
                      identical(a, action) ? RiboAction(a.kind, ids: ids, value: a.value) : a,
                ],
              ),
            )
          else
            m,
      ],
      busy: state.busy,
      looking: state.looking,
      failure: state.failure,
      retry: state.retry,
    );
  }

  void clear() => state = const RiboChatState();
}

final riboChatProvider = NotifierProvider<RiboChat, RiboChatState>(RiboChat.new);
