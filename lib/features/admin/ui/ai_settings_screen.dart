import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../data/admin_repository.dart';
import '../domain/admin_dashboard.dart';
import 'admin_frame.dart';

/// Same bound as the server (`MAX_CEILING` in functions/src/admin.ts).
const maxAiCeiling = 100000;

/// The server switch of the AI and the day's ceiling. Both take effect at the next call, without a release.
class AiSettingsScreen extends ConsumerWidget {
  const AiSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminFrame(
    page: AdminPage.ai,
    child: AsyncView(
      // The whole value: a failed reload keeps the last figures instead of an error page.
      value: ref.watch(adminDashboardProvider),
      onRetry: () => ref.invalidate(adminDashboardProvider),
      builder: (board) => _Settings(board.ia),
    ),
  );
}

class _Settings extends ConsumerStatefulWidget {
  const _Settings(this.ia);

  final AiState ia;

  @override
  ConsumerState<_Settings> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<_Settings> {
  /// What the server last answered. A reload that fails keeps showing it, never the value from before the save.
  late AiState _ia = widget.ia;
  late final _ceiling = TextEditingController(text: '${widget.ia.plafondIaParJour}');
  bool _busy = false;

  @override
  void didUpdateWidget(_Settings old) {
    super.didUpdateWidget(old);
    // A new value read from the server (a reload that worked) wins.
    if (widget.ia != old.ia) {
      _ia = widget.ia;
      if (int.tryParse(_ceiling.text) != _ia.plafondIaParJour) _ceiling.text = '${_ia.plafondIaParJour}';
    }
  }

  @override
  void dispose() {
    _ceiling.dispose();
    super.dispose();
  }

  int? get _typed {
    final value = int.tryParse(_ceiling.text.trim());
    return value != null && value >= 0 && value <= maxAiCeiling ? value : null;
  }

  Future<void> _save({bool? agentActif, int? plafond}) async {
    setState(() => _busy = true);
    try {
      final saved = await ref.read(adminRepositoryProvider).setAgent(agentActif: agentActif, plafondIaParJour: plafond);
      if (mounted) setState(() => _ia = saved);
      ref.read(analyticsProvider).log('admin_ia_reglee', {
        if (agentActif != null) 'agent_actif': agentActif ? 1 : 0,
        'plafond': ?plafond,
      });
      ref.invalidate(adminDashboardProvider);
      if (mounted) {
        showMessage(context, context.t('Enregistré. Effet au prochain appel.', 'Saved. Applies to the next call.'));
      }
    } catch (error) {
      if (mounted) showMessage(context, failureText(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(bool on) async {
    if (!on) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.t('Couper l’IA pour tout le monde ?', 'Turn the AI off for everyone?')),
          content: Text(
            context.t(
              'La photo, l’assistant d’installation, Ribo et l’aide à la rédaction se mettent en pause dès le prochain appel. Le reste de l’app continue : liste à cocher, recettes, mode cuisine.',
              'Photo, setup assistant, Ribo and writing help pause from the next call. The rest of the app keeps working: checklist, recipes, cook mode.',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Annuler', 'Cancel'))),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.t('Couper l’IA', 'Turn off')),
            ),
          ],
        ),
      );
      if (sure != true) return;
    }
    await _save(agentActif: on);
  }

  @override
  Widget build(BuildContext context) {
    final ia = _ia;
    final theme = Theme.of(context);
    final palette = context.palette;
    final typed = _typed;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    title: Text(context.t('IA en marche', 'AI running'), style: theme.textTheme.titleMedium),
                    subtitle: Text(
                      ia.agentActif
                          ? context.t(
                              'Chaque appel passe par le plafond ci-dessous.',
                              'Every call goes through the ceiling below.',
                            )
                          : context.t(
                              'Coupée : aucun appel au modèle, donc aucun coût.',
                              'Off: no call to the model, so no cost.',
                            ),
                    ),
                    value: ia.agentActif,
                    onChanged: _busy ? null : _toggle,
                  ),
                ),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Text(context.t('Aujourd’hui', 'Today'), style: theme.textTheme.titleMedium),
                        Text(
                          context.t(
                            '${ia.aujourdhui} appels sur ${ia.plafondIaParJour} · dont ${ia.nouveaux} par des comptes de moins d’un jour · hier : ${ia.hier}',
                            '${ia.aujourdhui} calls out of ${ia.plafondIaParJour} · ${ia.nouveaux} by accounts under a day old · yesterday: ${ia.hier}',
                          ),
                        ),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: ia.used,
                            minHeight: 8,
                            color: ia.used >= 0.8 ? palette.chili : palette.leaf,
                            backgroundColor: palette.sunken,
                            semanticsLabel: context.t('Part du plafond utilisée', 'Share of the ceiling used'),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 12,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _ceiling,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: InputDecoration(
                                  labelText: context.t(
                                    'Plafond d’appels par jour, pour tous',
                                    'Daily call ceiling, for everyone',
                                  ),
                                  helperText: context.t(
                                    'Entre 0 et $maxAiCeiling. Les comptes de moins d’un jour en partagent la moitié.',
                                    'From 0 to $maxAiCeiling. Accounts under a day old share half of it.',
                                  ),
                                  errorText: typed == null && _ceiling.text.isNotEmpty
                                      ? context.t(
                                          'Nombre entre 0 et $maxAiCeiling.',
                                          'A number from 0 to $maxAiCeiling.',
                                        )
                                      : null,
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: FilledButton(
                                onPressed: _busy || typed == null || typed == ia.plafondIaParJour
                                    ? null
                                    : () => _save(plafond: typed),
                                child: Text(context.t('Enregistrer', 'Save')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Text(
                  context.t(
                    'Ce réglage est celui du serveur : il protège le coût, avec effet immédiat. L’interrupteur « agent_actif » de Remote Config, lui, cache seulement les boutons de l’IA dans l’app.',
                    'This is the server setting: it protects the cost, immediately. The Remote Config switch « agent_actif » only hides the AI buttons in the app.',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(color: palette.muted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
