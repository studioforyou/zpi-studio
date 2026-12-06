import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainee_profile_history_api.dart';
import 'package:mobile/features/trainings/presentation/trainee_profile_history_screen.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// The entry to a trainee's change history at the top of the "Profil" tab,
/// with the last change and how many changes are new since the last visit.
class TraineeHistoryEntry extends ConsumerWidget {
  const TraineeHistoryEntry({
    required this.query,
    required this.traineeName,
    this.onShowCard,
    super.key,
  });

  final TraineeOverviewQuery query;
  final String traineeName;

  /// Shows the trainee's card; "Zobacz w karcie" is hidden without it.
  final VoidCallback? onShowCard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final history = ref.watch(traineeProfileHistoryProvider(query));
    final seen = ref.watch(profileHistorySeenProvider(query)).value;
    final newest = history.value?.entries.firstOrNull;
    final unseen = history.value == null
        ? 0
        : unseenCount(history.value!, seen);
    final subtitle = switch (history) {
      AsyncData() when newest == null => l10n.traineeHistoryNoneYet,
      AsyncData() => _lastChange(l10n, newest!),
      AsyncError() => l10n.traineeHistoryUnavailable,
      _ => null,
    };
    return Semantics(
      button: true,
      child: InkWell(
        key: const Key('traineeHistoryEntry'),
        onTap: () => _open(context),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: sp.page, vertical: sp.l),
          decoration: BoxDecoration(border: Border(bottom: ct.hairline)),
          child: Row(
            children: [
              Icon(Icons.history, size: ct.sizes.icon, color: c.ink),
              SizedBox(width: sp.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            l10n.traineeHistoryTitle,
                            style: ct.text.rowTitle,
                          ),
                        ),
                        if (unseen > 0) ...[
                          SizedBox(width: sp.s),
                          _NewBadge(l10n.traineeHistoryNew(unseen)),
                        ],
                      ],
                    ),
                    if (subtitle != null) ...[
                      SizedBox(height: sp.xxs),
                      Text(subtitle, style: ct.text.meta),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: ct.sizes.icon, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    final showCard = onShowCard;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (route) => TraineeProfileHistoryScreen(
          query: query,
          traineeName: traineeName,
          onShowCard: showCard == null
              ? null
              : () {
                  Navigator.of(route).pop();
                  showCard();
                },
        ),
      ),
    );
  }

  static String _lastChange(AppLocalizations l10n, ProfileHistoryEntry entry) {
    final now = DateTime.now();
    final at = entry.occurredAt;
    final day = DateTime(at.year, at.month, at.day);
    final today = DateTime(now.year, now.month, now.day);
    final time = DateFormat('HH:mm', 'pl').format(at);
    final date = day == today
        ? '${l10n.traineeHistoryToday.toLowerCase()}, $time'
        : day == today.subtract(const Duration(days: 1))
        ? '${l10n.traineeHistoryYesterday.toLowerCase()}, $time'
        : DateFormat('d.MM.y', 'pl').format(at);
    final name = entry.actorName;
    return name == null
        ? l10n.traineeHistoryLastNoName(date)
        : l10n.traineeHistoryLast(date, name);
  }
}

/// "1 nowa": the number of new changes in a neutral outlined pill; nothing
/// for the trainer to act on, so not orange.
class _NewBadge extends StatelessWidget {
  const _NewBadge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Container(
      key: const Key('traineeHistoryNew'),
      constraints: BoxConstraints(minHeight: ct.sizes.badge),
      padding: EdgeInsets.symmetric(horizontal: ct.spacing.s),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border.all(color: ct.colors.line, width: ct.shape.hairline),
        borderRadius: BorderRadius.circular(ct.sizes.badge / 2),
      ),
      child: Text(text, style: ct.text.badge.copyWith(color: ct.colors.ink)),
    );
  }
}
