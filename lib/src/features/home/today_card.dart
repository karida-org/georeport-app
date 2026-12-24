import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../api/models/bundle.dart';
import '../../brand/contours.dart';
import '../../brand/georeport_colors.dart';
import '../../nav/maps_handoff.dart';
import '../../theme.dart';
import 'today_providers.dart';

/// How many issues the dashboard card lists before deferring to the full
/// issue list.
const _todayCardLimit = 5;

/// The day's plate: assigned issues due today or overdue, each one tap from
/// its detail and one tap from turn-by-turn navigation. Hidden when nothing
/// is due, which is a good day.
class TodayCard extends ConsumerWidget {
  const TodayCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final issues = ref.watch(todayIssuesProvider);
    if (issues.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    // The card is dark artwork in both themes, so its content always uses
    // the dark theme.
    return Theme(
      data: georeportDarkTheme,
      child: Builder(
        builder: (context) => Card(
          color: GeoreportColors.pine,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TodayHeader(title: l10n.todayCardTitle(issues.length)),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final issue in issues.take(_todayCardLimit))
                      _TodayRow(issue: issue),
                    if (issues.length > _todayCardLimit)
                      TextButton(
                        onPressed: () => context.go('/issues'),
                        child: Text(
                          l10n.todayCardMore(issues.length - _todayCardLimit),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodayHeader extends StatelessWidget {
  const _TodayHeader({required this.title});

  final String title;

  static const _artworkHeight = 104.0;

  @override
  Widget build(BuildContext context) {
    // Grows with the text size instead of cutting the title off. The artwork
    // does not grow, so its bright rings stay clear of the title.
    return Stack(
      children: [
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _artworkHeight,
          child: ContourArt(layout: ContourLayout.card),
        ),
        Container(
          constraints: const BoxConstraints(minHeight: _artworkHeight),
          alignment: Alignment.bottomLeft,
          // Room for the bright rings on the right.
          padding: const EdgeInsets.fromLTRB(16, 12, 150, 12),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _TodayRow extends ConsumerWidget {
  const _TodayRow({required this.issue});

  final BundleIssue issue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final summary = issue.summary;
    final dueDate = summary.dueDate!;
    // Date-only midnight: copyWith keeps the current milliseconds, which put
    // the threshold a few hundred ms past midnight and made everything due
    // TODAY compare as overdue.
    final now = DateTime.now();
    final overdue = dueDate.isBefore(DateTime(now.year, now.month, now.day));
    final destination = representativePoint(issue.geometry);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => context.push('/issues/${summary.id}'),
      title: Text(
        '#${summary.id} ${summary.subject}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        l10n.issuesDueDate(
          DateFormat.MMMd(Localizations.localeOf(context).toString())
              .format(dueDate),
        ),
        style: TextStyle(
          color: overdue ? Theme.of(context).colorScheme.error : null,
        ),
      ),
      trailing: destination == null
          ? null
          : IconButton(
              icon: const Icon(Icons.navigation_outlined),
              color: GeoreportColors.lime,
              tooltip: l10n.todayNavigateTooltip,
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final launched = await launchDirections(destination);
                if (!launched) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(l10n.todayNavigateFailed)),
                  );
                }
              },
            ),
    );
  }
}
