import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/async_view.dart';
import '../features/admin/ui/admin_screen.dart';
import '../features/admin/ui/ai_settings_screen.dart';
import '../features/admin/ui/appliances_admin_screen.dart';
import '../features/admin/ui/applications_screen.dart';
import '../features/admin/ui/approvals_tab.dart';
import '../features/admin/ui/cuisines_admin_screen.dart';
import '../features/usage/ui/usage_screen.dart';
import '../features/auth/auth_providers.dart';
import '../features/auth/domain/session.dart';
import '../features/auth/ui/sign_in_screen.dart';
import '../features/auth/ui/sign_up_screen.dart';
import '../features/capture/ui/photo_screen.dart';
import '../features/contribute/ui/contribute_screen.dart';
import '../features/cook_mode/ui/cook_history_screen.dart';
import '../features/cook_mode/ui/cook_mode_screen.dart';
import '../features/cuisine_choice/ui/cuisine_choice_screen.dart';
import '../features/home/ui/home_screen.dart';
import '../features/ingredients/domain/detection.dart';
import '../features/ingredients/domain/ingredient.dart';
import '../features/ingredients/ui/ingredients_screen.dart';
import '../features/kitchen/ui/kitchen_screen.dart';
import '../features/kitchen_setup/ui/setup_screen.dart';
import '../features/recipe/ui/recipe_screen.dart';
import '../features/agent/ui/agent_review_screen.dart';
import '../features/ressource/interview/ui/cook_interview_screen.dart';
import '../features/ressource/recipe_editor/ui/recipe_editor_screen.dart';
import '../features/ressource/recipe_editor/ui/ressource_screen.dart';
import '../features/ressource/review_queue/ui/review_queue_screen.dart';
import '../features/stores/ui/stores_screen.dart';
import '../features/suggestions/ui/suggestions_screen.dart';
import '../features/cuisine_choice/ui/cuisine_screen.dart';
import '../features/cuisine_choice/ui/explore_screen.dart';
import '../features/lists/ui/shopping_screen.dart';
import '../features/profile/ui/profile_screen.dart';
import '../features/profile/ui/credits_screen.dart';
import '../features/profile/ui/welcome_screen.dart';
import '../features/ribo/ui/ribo_screen.dart';
import '../features/subscription/ui/paywall_screen.dart';
import 'guard.dart';
import 'shell.dart';
import 'l10n/lang.dart';
import '../features/onboarding/data/intro_store.dart';
import '../features/onboarding/ui/intro_screen.dart';
import '../features/onboarding/ui/language_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final session = ValueNotifier<Session>(ref.read(sessionProvider));
  ref.listen(sessionProvider, (_, next) => session.value = next);
  final language = ValueNotifier<Lang?>(ref.read(languageProvider));
  ref.listen(languageProvider, (_, next) => language.value = next);
  final intro = ValueNotifier<bool>(ref.read(introSeenProvider));
  ref.listen(introSeenProvider, (_, next) => intro.value = next);
  final router = GoRouter(
    refreshListenable: Listenable.merge([session, language, intro]),
    redirect: (_, state) =>
        guard(session.value, state.uri, languageChosen: language.value != null, introSeen: intro.value),
    errorBuilder: (context, _) => Scaffold(
      body: MessageView(
        icon: Icons.search_off,
        message: context.t('Cette page n’existe pas.', 'This page doesn’t exist.'),
        actions: [
          FilledButton(onPressed: () => context.go('/'), child: Text(context.t('Retour à l’accueil', 'Back to home'))),
        ],
      ),
    ),
    routes: [
      GoRoute(
        path: '/chargement',
        builder: (_, _) => const Scaffold(body: LoadingView()),
      ),
      GoRoute(
        path: '/langue',
        builder: (_, state) => LanguageScreen(next: state.uri.queryParameters['de'] ?? '/'),
      ),
      GoRoute(
        path: '/decouvrir',
        builder: (_, state) => IntroScreen(next: state.uri.queryParameters['de'] ?? '/'),
      ),
      GoRoute(path: '/connexion', pageBuilder: (context, state) => _fade(context, state, const SignInScreen())),
      GoRoute(
        path: '/creer-compte',
        pageBuilder: (context, state) =>
            _fade(context, state, SignUpScreen(next: state.uri.queryParameters['de'] ?? '/')),
      ),
      GoRoute(
        path: '/bienvenue',
        pageBuilder: (context, state) =>
            _fade(context, state, WelcomeScreen(next: safeTarget(state.uri.queryParameters['de']))),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/', builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/explorer', builder: (_, _) => const ExploreScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/ribo', builder: (_, _) => const RiboScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/ma-cuisine', builder: (_, _) => const KitchenScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/courses', builder: (_, _) => const ShoppingScreen())],
          ),
        ],
      ),
      GoRoute(path: '/profil', builder: (_, _) => const ProfileScreen()),
      GoRoute(path: '/abonnement', builder: (_, _) => const PaywallScreen()),
      GoRoute(path: '/historique', builder: (_, _) => const CookHistoryScreen()),
      GoRoute(path: '/credits', builder: (_, _) => const CreditsScreen()),
      GoRoute(
        path: '/photo',
        builder: (_, state) => PhotoScreen(mode: PhotoScanMode.fromId(state.uri.queryParameters['mode'])),
      ),
      GoRoute(
        path: '/ou-acheter',
        builder: (_, state) => StoresScreen(
          items: [
            for (final id in (state.uri.queryParameters['articles'] ?? '').split(','))
              if (id.isNotEmpty) id,
          ],
        ),
      ),
      GoRoute(path: '/installation', builder: (_, _) => const SetupScreen()),
      GoRoute(
        path: '/ingredients',
        builder: (_, state) => IngredientsScreen(
          zone: Zone.values.where((z) => z.id == state.uri.queryParameters['zone']).firstOrNull,
          thenChooseCuisine: state.uri.queryParameters['suite'] == 'cuisines',
        ),
      ),
      GoRoute(path: '/cuisines', builder: (_, _) => const CuisineChoiceScreen()),
      GoRoute(
        path: '/cuisine/:id',
        builder: (_, state) => CuisineScreen(cuisineId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/plats',
        builder: (_, state) => SuggestionsScreen(cuisineId: state.uri.queryParameters['cuisine']),
      ),
      GoRoute(
        path: '/recette/:id',
        builder: (_, state) => RecipeScreen(recipeId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'cuisiner',
            builder: (_, state) => CookModeScreen(
              recipeId: state.pathParameters['id']!,
              servings: int.tryParse(state.uri.queryParameters['portions'] ?? ''),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/ressource',
        builder: (_, _) => const RessourceScreen(),
        routes: [
          GoRoute(path: 'signalements', builder: (_, _) => const ReviewQueueScreen()),
          GoRoute(path: 'assistant', builder: (_, _) => const AgentReviewScreen()),
          GoRoute(
            path: 'recette/:id',
            builder: (_, state) {
              final id = state.pathParameters['id']!;
              return RecipeEditorScreen(
                recipeId: id == 'nouvelle' ? null : id,
                cuisineId: state.uri.queryParameters['cuisine'],
                startByVoice: state.uri.queryParameters['voix'] == '1',
              );
            },
            routes: [
              GoRoute(
                path: 'affiner',
                builder: (_, state) => CookInterviewScreen(recipeId: state.pathParameters['id']!),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/contribuer', builder: (_, _) => const ContributeScreen()),
      GoRoute(
        path: '/admin',
        // Old links (`?onglet=approuver`) now open their own page.
        redirect: (_, state) =>
            state.uri.path == '/admin' && state.uri.queryParameters['onglet'] == 'approuver' ? '/admin/approbations' : null,
        builder: (_, _) => const AdminScreen(),
        routes: [
          GoRoute(path: 'candidatures', builder: (_, _) => const ApplicationsScreen()),
          GoRoute(path: 'approbations', builder: (_, _) => const ApprovalsScreen()),
          GoRoute(path: 'cuisines', builder: (_, _) => const CuisinesAdminScreen()),
          GoRoute(path: 'appareils', builder: (_, _) => const AppliancesAdminScreen()),
          GoRoute(path: 'ia', builder: (_, _) => const AiSettingsScreen()),
          GoRoute(path: 'temps', builder: (_, _) => const UsageScreen()),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  ref.onDispose(session.dispose);
  ref.onDispose(language.dispose);
  ref.onDispose(intro.dispose);
  return router;
});

/// The pages of the arrival melt into each other: they share the same night green.
Page<void> _fade(BuildContext context, GoRouterState state, Widget child) => CustomTransitionPage(
  key: state.pageKey,
  transitionDuration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 360),
  transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
  child: child,
);
