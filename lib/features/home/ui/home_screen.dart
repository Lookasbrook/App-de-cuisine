import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/app_config.dart';
import '../../../core/firebase/crash_reporter.dart';
import '../../../core/firebase/feature_flags.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/session.dart';
import '../../kitchen/data/kitchen_repository.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('accueil_vu');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session is! SignedIn) return const Scaffold();
    final roles = session.profile.roles;
    final kitchen = ref.watch(kitchenProvider);
    final empty = kitchen.value?.articles.isEmpty ?? true;
    return Scaffold(
      appBar: AppBar(
        title: const Text('app-cuisine'),
        actions: [
          IconButton(
            tooltip: 'Me déconnecter',
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Qu’est-ce qu’on cuisine ?',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.push(empty ? '/ingredients?suite=cuisines' : '/cuisines'),
                  child: const Text('Trouver un plat'),
                ),
                if (ref.watch(photoEnabledProvider)) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/photo'),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Photographier ce que j’ai'),
                  ),
                ],
                const SizedBox(height: 24),
                Card(
                  child: ListTile(
                    title: const Text('Ma cuisine'),
                    subtitle: switch (kitchen) {
                      AsyncValue(hasValue: true, :final value!) => Text(
                        value.articles.isEmpty
                            ? 'Ta cuisine est vide. Dis-moi ce que tu as.'
                            : '${value.articles.length} ingrédient${value.articles.length > 1 ? 's' : ''}',
                      ),
                      AsyncValue(:final error?) => Text(Failure.from(error).message),
                      _ => const Align(alignment: Alignment.centerLeft, child: Text('Chargement…')),
                    },
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/ma-cuisine'),
                  ),
                ),
                if (kitchen.hasValue && kitchen.value!.config == null)
                  _link('Installer ma cuisine avec l’assistant', '/installation', Icons.chat_bubble_outline),
                _link('Ajoute les recettes de ton pays', '/contribuer', Icons.public),
                if (roles.canOpenRessource) _link('Mes recettes à valider', '/ressource', Icons.menu_book_outlined),
                if (roles.admin) _link('Tableau de bord', '/admin', Icons.admin_panel_settings_outlined),
                if (ref.watch(appConfigProvider).env != AppEnv.prod)
                  TextButton(
                    onPressed: ref.read(crashReporterProvider).testCrash,
                    child: const Text('Plantage de test (dev)'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _link(String label, String route, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(label),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(route),
      ),
    ),
  );
}
