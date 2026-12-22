import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/async_view.dart';
import '../data/usage_repository.dart';
import '../domain/usage.dart';

/// For the owner: where people spend their time, and where nobody goes.
class UsageScreen extends ConsumerStatefulWidget {
  const UsageScreen({super.key});

  @override
  ConsumerState<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends ConsumerState<UsageScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.t('Temps par section', 'Time per section'))),
    body: PageBody(
      maxWidth: 800,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: SegmentedButton<int>(
              expandedInsets: EdgeInsets.zero,
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 1, label: Text(context.t('Aujourd’hui', 'Today'))),
                ButtonSegment(value: 7, label: Text(context.t('7 jours', '7 days'))),
                ButtonSegment(value: 30, label: Text(context.t('30 jours', '30 days'))),
              ],
              selected: {_days},
              onSelectionChanged: (v) => setState(() => _days = v.single),
            ),
          ),
          Expanded(
            child: AsyncView(
              value: ref.watch(usageReportProvider(_days)),
              onRetry: () => ref.invalidate(usageReportProvider(_days)),
              builder: (report) => report.people.isEmpty
                  ? MessageView(
                      icon: Icons.timer_outlined,
                      message: context.t(
                        'Rien à montrer pour cette période. Le temps s’ajoute quand une personne quitte l’app.',
                        'Nothing to show for this period. Time is added when someone leaves the app.',
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => ref.refresh(usageReportProvider(_days).future),
                      child: _Report(report),
                    ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Report extends StatelessWidget {
  const _Report(this.report);

  final UsageReport report;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final used = report.sections.where((s) => s.people > 0).toList();
    final unused = report.sections.where((s) => s.people == 0).toList();
    final people = report.people.length;
    final longest = used.first.use.seconds;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Text(
          context.t(
            '$people personne${people > 1 ? 's' : ''}, ${spokenDuration(report.seconds ~/ people)} chacune en moyenne',
            '$people ${people > 1 ? 'people' : 'person'}, ${spokenDuration(report.seconds ~/ people)} each on average',
          ),
          style: text.titleLarge,
        ),
        const SizedBox(height: 20),
        for (final s in used) _SectionLine(s, share: longest == 0 ? 0 : s.use.seconds / longest, people: people),
        if (unused.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(context.t('Personne n’y est allé', 'Nobody went there'), style: text.titleMedium),
          const SizedBox(height: 4),
          Text(
            unused.map((s) => s.section.label(context.lang)).join(', '),
            style: text.bodyMedium?.copyWith(color: context.palette.muted),
          ),
        ],
        const SizedBox(height: 32),
        Text(context.t('Par personne', 'By person'), style: text.titleLarge),
        const SizedBox(height: 4),
        Text(
          context.t('Sans nom : tu vois les habitudes, pas l’identité.', 'No names: you see habits, not identities.'),
          style: text.bodyMedium?.copyWith(color: context.palette.muted),
        ),
        const SizedBox(height: 8),
        for (final (i, person) in report.people.take(50).indexed)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            title: Text(context.t('Personne ${i + 1}', 'Person ${i + 1}')),
            subtitle: Text(
              context.t(
                '${spokenDuration(person.seconds)} en ${person.days} jour${person.days > 1 ? 's' : ''}, surtout ${person.sections.first.key.label(Lang.fr)}',
                '${spokenDuration(person.seconds)} over ${person.days} day${person.days > 1 ? 's' : ''}, mostly ${person.sections.first.key.label(Lang.en)}',
              ),
            ),
            children: [
              for (final MapEntry(key: section, value: use) in person.sections)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(section.label(context.lang), style: text.bodyMedium)),
                      Text(spokenDuration(use.seconds), style: text.titleSmall),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ),
      ],
    );
  }
}

class _SectionLine extends StatelessWidget {
  const _SectionLine(this.report, {required this.share, required this.people});

  final SectionReport report;
  final double share;
  final int people;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final visits = report.use.visits;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(report.section.label(context.lang), style: text.titleMedium)),
                Text(spokenDuration(report.use.seconds), style: text.titleMedium),
              ],
            ),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: share,
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
                backgroundColor: p.sunken,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.t(
                '${report.people} sur $people y sont allés, $visits visite${visits > 1 ? 's' : ''} de ${spokenDuration(report.secondsPerVisit)}',
                '${report.people} of $people went there, $visits visit${visits > 1 ? 's' : ''} of ${spokenDuration(report.secondsPerVisit)}',
              ),
              style: text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
