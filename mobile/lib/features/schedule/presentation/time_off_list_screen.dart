import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/features/schedule/data/time_off_api.dart';
import 'package:mobile/features/schedule/presentation/availability_screen.dart';
import 'package:mobile/features/schedule/presentation/time_off_widgets.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// "Moje urlopy": every request of the trainer, waiting ones first. Tapping a
/// request that is still ahead pops its first day for the calendar to show.
class TimeOffListScreen extends ConsumerWidget {
  const TimeOffListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    return EarlierLayouts.off(
      child: Scaffold(
        backgroundColor: ct.colors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubPageHeader(
              backLabel: l10n.navAvailability,
              title: l10n.timeOffListTitle,
            ),
            Expanded(
              child: switch (ref.watch(authControllerProvider)) {
                AuthRestoring() || Unauthenticated() => const SizedBox(),
                Authenticated(:final session) =>
                  ref
                      .watch(ownTimeOffProvider(session.accountId))
                      .when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (_, _) => ClientErrorState(
                          text: l10n.timeOffListLoadError,
                          retryLabel: l10n.availabilityRetry,
                          onRetry: () => ref.invalidate(
                            ownTimeOffProvider(session.accountId),
                          ),
                        ),
                        data: (entries) => _TimeOffList(
                          entries: entries,
                          now: ref.watch(availabilityNowProvider),
                        ),
                      ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeOffList extends StatelessWidget {
  const _TimeOffList({required this.entries, required this.now});

  final List<TimeOff> entries;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(sp.xl),
          child: Text(
            l10n.timeOffListEmpty,
            textAlign: TextAlign.center,
            style: ct.text.body.copyWith(color: ct.colors.muted),
          ),
        ),
      );
    }

    bool ahead(TimeOff entry) => entry.endsAt.isAfter(now);
    final pending = [
      for (final entry in entries)
        if (entry.status == TimeOffStatus.requested && ahead(entry)) entry,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final upcoming = [
      for (final entry in entries)
        if (entry.status == TimeOffStatus.approved && ahead(entry)) entry,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final past = [
      for (final entry in entries)
        if (!pending.contains(entry) && !upcoming.contains(entry)) entry,
    ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));

    List<Widget> section(
      String label,
      List<TimeOff> items, {
      bool faded = false,
    }) => [
      SectionLabel(label),
      DecoratedBox(
        decoration: BoxDecoration(border: Border(top: ct.hairline)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final entry in items)
              _TimeOffRow(entry: entry, now: now, faded: faded),
          ],
        ),
      ),
    ];

    return ListView(
      padding: EdgeInsets.only(bottom: sp.xl),
      children: [
        if (pending.isNotEmpty) ...section(l10n.timeOffListPending, pending),
        if (upcoming.isNotEmpty) ...section(l10n.timeOffListUpcoming, upcoming),
        if (past.isNotEmpty)
          ...section(l10n.timeOffListPast, past, faded: true),
        if (pending.isNotEmpty || upcoming.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(sp.page, sp.l, sp.page, 0),
            child: Text(
              l10n.timeOffListHint,
              textAlign: TextAlign.center,
              style: ct.text.meta,
            ),
          ),
      ],
    );
  }
}

/// One request: its dates, kind and status, the reason and the studio's
/// note. Past ones are faded and cannot be opened.
class _TimeOffRow extends StatelessWidget {
  const _TimeOffRow({
    required this.entry,
    required this.now,
    this.faded = false,
  });

  final TimeOff entry;
  final DateTime now;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final note = entry.decisionNote;
    final reason = entry.reason;
    final content = Container(
      padding: EdgeInsets.symmetric(
        horizontal: sp.page,
        vertical: sp.rowVertical,
      ),
      decoration: BoxDecoration(border: Border(bottom: ct.hairline)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: sp.xxs,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  formatTimeOffPeriod(l10n, entry.startsAt, entry.endsAt),
                  style: ct.text.rowTitle,
                ),
              ),
              SizedBox(width: sp.m),
              Flexible(
                flex: 0,
                child: TimeOffStatusDot(status: entry.status, short: true),
              ),
            ],
          ),
          Text(timeOffKindLabel(l10n, entry.kind), style: ct.text.meta),
          if (reason != null && reason.isNotEmpty)
            Text(reason, style: ct.text.meta),
          if (note != null && note.isNotEmpty)
            Text(
              l10n.timeOffStudioNote(note),
              style: ct.text.meta.copyWith(color: ct.colors.ink),
            ),
        ],
      ),
    );
    return faded
        ? Opacity(
            key: Key('time-off-card-${entry.id}'),
            opacity: ct.availability.pastOpacity,
            child: content,
          )
        : InkWell(
            key: Key('time-off-card-${entry.id}'),
            onTap: () => Navigator.of(context).pop(
              entry.startsAt.isAfter(now)
                  ? DateUtils.dateOnly(entry.startsAt)
                  : DateUtils.dateOnly(now),
            ),
            child: content,
          );
  }
}
