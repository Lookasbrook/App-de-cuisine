import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/brand.dart';
import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../data/intro_store.dart';
import 'widgets/cook_scene.dart';
import 'widgets/photo_wall.dart';
import 'widgets/plate_stage.dart';

/// The presentation, before any account: what the app is, then how it works in three steps.
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key, this.next = '/'});

  /// Where to go afterwards; the guard adds the sign-in page when it is needed.
  final String next;

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen> with SingleTickerProviderStateMixin {
  static const _tables = [
    (photo: 'assets/photos/pho-bo.jpg', flag: '🇻🇳', name: 'Phở'),
    (photo: 'assets/photos/poutine.jpg', flag: '🇨🇦', name: 'Poutine'),
    (photo: 'assets/photos/thiou.jpg', flag: '🇸🇳', name: 'Thiou'),
    (photo: 'assets/photos/tacos-poulet.jpg', flag: '🇲🇽', name: 'Tacos'),
    (photo: 'assets/photos/masala-dosa.jpg', flag: '🇮🇳', name: 'Masala dosa'),
  ];

  static const _last = 3;

  final _pages = PageController();
  late final AnimationController _timer = AnimationController(vsync: this, duration: const Duration(seconds: 7));
  Timer? _tour;
  int _page = 0;
  int _table = 0;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('presentation_commence');
  }

  @override
  void dispose() {
    _tour?.cancel();
    _timer.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _onPage(int page) {
    unawaited(HapticFeedback.selectionClick());
    ref.read(analyticsProvider).log('presentation_etape', {'etape': page + 1});
    setState(() => _page = page);
    _tour?.cancel();
    final still = MediaQuery.disableAnimationsOf(context);
    if (page == 2 && !still) {
      // One trip around the table, then it rests.
      var left = _tables.length;
      _tour = Timer.periodic(const Duration(milliseconds: 1900), (timer) {
        if (--left <= 0) timer.cancel();
        setState(() => _table = (_table + 1) % _tables.length);
      });
    }
    if (page == 3) still ? _timer.value = 1 : _timer.forward(from: 0);
  }

  void _turn(int by) {
    final to = _page + by;
    if (to < 0 || to > _last) return;
    if (MediaQuery.disableAnimationsOf(context)) return _pages.jumpToPage(to);
    unawaited(_pages.animateToPage(to, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic));
  }

  void _next() {
    if (_page < _last) return _turn(1);
    ref.read(analyticsProvider).log('presentation_finie');
    unawaited(_leave(create: true));
  }

  Future<void> _leave({bool create = false}) async {
    final router = GoRouter.of(context);
    // Watched again from the profile: back to it.
    if (router.canPop()) return router.pop();
    await ref.read(introSeenProvider.notifier).done();
    router.go(
      create
          ? Uri(path: '/creer-compte', queryParameters: widget.next == '/' ? null : {'de': widget.next}).toString()
          : widget.next,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final table = _tables[_table];
    final words = [
      (
        title: context.t('Que cuisiner avec ce que tu as ?', 'What can you cook with what you have?'),
        body: context.t(
          '$appName, c’est la cuisine assistée par l’IA : des plats faisables chez toi, d’Afrique de l’Ouest, du Québec et d’ailleurs.',
          '$appName is AI-assisted cooking: dishes you can make at home, from West Africa, Québec and beyond.',
        ),
      ),
      (
        title: context.t('D’abord, montre ce que tu as', 'First, show what you have'),
        body: context.t(
          'Photographie ton frigo ou coche tes ingrédients. L’IA les reconnaît, tu corriges.',
          'Photograph your fridge or tick your ingredients. The AI spots them, you correct.',
        ),
      ),
      (
        title: context.t('Ensuite, choisis un pays', 'Next, pick a country'),
        body: context.t(
          'Tu vois les plats possibles avec ce que tu as, et ce qu’il manque. Aucune recette n’est inventée par l’IA.',
          'See the dishes you can make, and what’s missing. The AI never makes a recipe up.',
        ),
      ),
      (
        title: context.t('Puis cuisine pas à pas', 'Then cook step by step'),
        body: context.t(
          'Les étapes sont lues à voix haute, les minuteurs sont prêts, et tes allergies sont prises en compte.',
          'Steps are read aloud, timers are ready, and your allergies are taken into account.',
        ),
      ),
    ];
    // Watched again from the profile, by someone who has an account.
    final again = GoRouter.of(context).canPop();
    final last = _page == _last;
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _turn(-1);
      },
      child: AnnotatedRegion(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: p.hero,
          body: Column(
            children: [
              Expanded(
                child: SafeArea(
                  bottom: false,
                  child: GestureDetector(
                    // The picture turns the page too, not only the words under it.
                    onHorizontalDragEnd: (details) {
                      final speed = details.primaryVelocity ?? 0;
                      if (speed.abs() > 200) _turn(speed < 0 ? 1 : -1);
                    },
                    child: Stack(
                      children: [
                        Positioned.fill(
                          top: _page == 0 ? 0 : 36,
                          child: AnimatedSwitcher(
                            duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 420),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            child: switch (_page) {
                              0 => Semantics(
                                key: const ValueKey('wall'),
                                label: context.t('Des plats du monde entier', 'Dishes from around the world'),
                                image: true,
                                child: PhotoWall(fade: p.hero),
                              ),
                              1 => const CookScene(key: ValueKey('chop'), act: CookAct.chop),
                              2 => Semantics(
                                key: const ValueKey('plate'),
                                label: context.t('Une assiette servie', 'A dish on its plate'),
                                image: true,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: PlateStage(photo: table.photo),
                                ),
                              ),
                              _ => const CookScene(key: ValueKey('stir'), act: CookAct.stir),
                            },
                          ),
                        ),
                        if (_page == 2)
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: 14,
                            child: Center(child: _Tag('${table.flag}  ${table.name}')),
                          ),
                        if (_page == 3) ...[
                          PositionedDirectional(
                            start: 20,
                            top: 48,
                            child: _Say(
                              delay: 0.06,
                              clock: _timer,
                              icon: Icons.volume_up_rounded,
                              text: context.t('« Laisse mijoter. »', '“Let it simmer.”'),
                            ),
                          ),
                          PositionedDirectional(
                            end: 20,
                            top: 104,
                            child: _Say(
                              delay: 0.22,
                              clock: _timer,
                              icon: Icons.shield_outlined,
                              text: context.t('Sans lait, comme demandé', 'No milk, as you asked'),
                            ),
                          ),
                        ],
                        PositionedDirectional(
                          top: 0,
                          end: 8,
                          child: TextButton(
                            style: TextButton.styleFrom(foregroundColor: p.onHero),
                            onPressed: () {
                              ref.read(analyticsProvider).log('presentation_passee', {'etape': _page + 1});
                              _leave(create: true);
                            },
                            child: Text(context.t('Passer', 'Skip')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: SafeArea(
                  top: false,
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: (MediaQuery.textScalerOf(context).scale(196))
                                .clamp(196, MediaQuery.sizeOf(context).height * 0.42),
                            child: PageView(
                              controller: _pages,
                              onPageChanged: _onPage,
                              children: [
                                for (final w in words)
                                  SingleChildScrollView(
                                    padding: const EdgeInsets.fromLTRB(24, 30, 24, 0),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      spacing: 10,
                                      children: [
                                        Semantics(
                                          header: true,
                                          child: Text(
                                            w.title,
                                            style: theme.textTheme.displaySmall?.copyWith(color: p.onHero),
                                          ),
                                        ),
                                        Text(w.body, style: theme.textTheme.bodyLarge?.copyWith(color: p.heroSub)),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.fromLTRB(24, 12, 24, again ? 20 : 4),
                            child: SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                runSpacing: 14,
                                children: [
                                  Semantics(
                                    label: context.t(
                                      'Page ${_page + 1} sur ${_last + 1}',
                                      'Page ${_page + 1} of ${_last + 1}',
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      spacing: 7,
                                      children: [
                                        for (var i = 0; i <= _last; i++)
                                          AnimatedContainer(
                                            duration: const Duration(milliseconds: 240),
                                            curve: Curves.easeOutCubic,
                                            width: i == _page ? 26 : 8,
                                            height: 8,
                                            decoration: BoxDecoration(
                                              color: i == _page ? p.mango : p.onHero.withValues(alpha: 0.25),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(backgroundColor: p.onHero, foregroundColor: p.hero),
                                    onPressed: _next,
                                    iconAlignment: IconAlignment.end,
                                    icon: const Icon(Icons.arrow_forward),
                                    label: Text(
                                      !last
                                          ? context.t('Suivant', 'Next')
                                          : again
                                          ? context.t('Terminer', 'Done')
                                          : context.t('Créer mon compte', 'Create my account'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (!again)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: TextButton(
                                style: TextButton.styleFrom(foregroundColor: p.onHero),
                                onPressed: () {
                                  ref.read(analyticsProvider).log('presentation_deja_membre', {'etape': _page + 1});
                                  _leave();
                                },
                                child: Text(context.t('J’ai déjà un compte', 'I already have an account')),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 260),
    child: Container(
      key: ValueKey(text),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(color: context.palette.card, borderRadius: BorderRadius.circular(14)),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// Something the app does while one cooks, popping in at its moment of the clock.
class _Say extends StatelessWidget {
  const _Say({required this.delay, required this.clock, required this.icon, required this.text});

  final double delay;
  final Animation<double> clock;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedBuilder(
      animation: clock,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.62),
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Icon(icon, size: 20, color: p.leaf),
            Flexible(child: Text(text, style: Theme.of(context).textTheme.labelLarge)),
          ],
        ),
      ),
      builder: (context, child) {
        final t = Curves.easeOutBack.transform(((clock.value - delay) / 0.07).clamp(0.0, 1.0));
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.scale(scale: 0.8 + 0.2 * t, alignment: Alignment.bottomLeft, child: child),
        );
      },
    );
  }
}
