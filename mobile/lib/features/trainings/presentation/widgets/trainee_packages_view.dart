import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/features/passes/presentation/pass_entries.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_makeups_section.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_pass_line.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// "Środa 25.11, 19:00": when a trainee's next training starts.
String traineeNextWhen(DateTime at) {
  final day = DateFormat('EEEE', 'pl').format(at);
  final capital = day.isEmpty ? day : day[0].toUpperCase() + day.substring(1);
  return '$capital ${DateFormat('d.MM, HH:mm').format(at)}';
}

/// The personal trainings still ahead that a pass pays for: their entries
/// are reserved.
int traineeReservedEntries(
  Iterable<TraineeTraining> trainings,
  String passId,
  DateTime now,
) => trainings
    .where(
      (training) =>
          training.passId == passId &&
          training.status != EventStatus.cancelled &&
          training.startsAt.isAfter(now),
    )
    .length;

/// The days ahead whose personal trainings reserve entries of the passes,
/// as long as the server reads at once.
ScheduleWindow traineeUpcomingWindow(DateTime today) => (
  from: DateTime(today.year, today.month, today.day),
  to: DateTime(today.year, today.month, today.day + 92),
);

/// The "Pakiety" tab of a trainee (#281): trainings to clear up, the active
/// pass for personal trainings like the client's pass, the next training,
/// make-ups and expired passes, then "Napisz" and "Zaplanuj trening".
class TraineePackagesView extends ConsumerStatefulWidget {
  const TraineePackagesView({
    super.key,
    required this.query,
    required this.details,
    required this.onRefresh,
    required this.onWrite,
    required this.onPlan,
    required this.onShowHistory,
  });

  final TraineeOverviewQuery query;
  final TraineeOverviewDetails details;
  final Future<void> Function() onRefresh;
  final VoidCallback onWrite;

  /// `null` for a trainee who no longer trains with the trainer.
  final VoidCallback? onPlan;

  /// Shows the Historia tab on a month.
  final ValueChanged<DateTime> onShowHistory;

  @override
  ConsumerState<TraineePackagesView> createState() =>
      _TraineePackagesViewState();
}

class _TraineePackagesViewState extends ConsumerState<TraineePackagesView> {
  String? _passId;
  bool _expiredOpen = false;

  List<TraineeTraining> _trainings(ScheduleWindow window) => [
    for (final event
        in ref
                .watch(
                  traineeCalendarProvider((
                    scope: widget.query.scope,
                    customerId: widget.query.customerId,
                    window: window,
                  )),
                )
                .value ??
            const <ScheduleEvent>[])
      if (event is TraineeTraining) event,
  ];

  Future<void> _pickPass(List<TraineePass> active, TraineePass selected) async {
    final l10n = AppLocalizations.of(context);
    final picked = await showPickerSheet<String>(
      context,
      kicker: l10n.traineeOverviewPackages,
      title: l10n.passesPickPass,
      selected: selected.id,
      options: [
        for (final pass in active)
          PickerOption(
            value: pass.id,
            title: pass.productName,
            subtitle: traineeListPassLine(l10n, pass),
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _passId = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final trainee = widget.details.trainee;
    final today = widget.details.checkedOn;
    final now = widget.details.checkedAt;
    final active = traineeActivePasses(trainee);
    final expired = traineeExpiredPasses(trainee);
    final selected =
        active.where((pass) => pass.id == _passId).firstOrNull ??
        active.firstOrNull;
    final recent = _trainings(traineeAttentionWindow(today));
    final toClear = traineeAttentionCount(recent, trainee.attentionTraining);
    final latestAttention =
        recent
            .where((training) => training.requiresAttention)
            .fold<TraineeTraining?>(
              null,
              (latest, training) =>
                  latest == null || training.startsAt.isAfter(latest.startsAt)
                  ? training
                  : latest,
            ) ??
        trainee.attentionTraining;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.onRefresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: sp.l),
              children: [
                if (toClear > 0)
                  InfoStrip(
                    key: const Key('traineeAttention'),
                    text: l10n.traineesToClear(toClear),
                    actionLabel: l10n.traineePackagesShowTraining,
                    topGap: false,
                    onAction: () {
                      final at = latestAttention?.startsAt ?? today;
                      widget.onShowHistory(DateTime(at.year, at.month));
                    },
                  ),
                if (selected == null)
                  _NoPass(trainee: trainee, lastExpired: expired.firstOrNull)
                else ...[
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      sp.page,
                      toClear > 0 ? sp.l : sp.section,
                      sp.page,
                      0,
                    ),
                    child: PickerField(
                      key: const Key('traineePassPicker'),
                      title: selected.productName,
                      status: StatusDot(
                        label: l10n.passStatusActive,
                        tone: StatusTone.ok,
                      ),
                      onTap: active.length > 1
                          ? () => _pickPass(active, selected)
                          : null,
                    ),
                  ),
                  _PassCard(
                    selected,
                    today: today,
                    reserved: () => traineeReservedEntries(
                      _trainings(traineeUpcomingWindow(today)),
                      selected.id,
                      now,
                    ),
                  ),
                ],
                _NextTraining(trainee.nextTraining),
                TraineeMakeupsBlock(query: widget.query),
                if (expired.isNotEmpty) ...[
                  SizedBox(height: sp.section),
                  AppRow(
                    key: const Key('traineeExpiredPasses'),
                    title: l10n.passesSectionExpired(expired.length),
                    dimmed: true,
                    bottomLine: true,
                    onTap: () => setState(() => _expiredOpen = !_expiredOpen),
                    trailing: Icon(
                      _expiredOpen ? Icons.expand_less : Icons.expand_more,
                      color: ct.colors.muted,
                      size: ct.sizes.icon,
                    ),
                  ),
                  if (_expiredOpen)
                    for (final pass in expired)
                      ColoredBox(
                        color: ct.colors.surface,
                        child: AppRow(
                          title: pass.productName,
                          subtitle: switch ((pass.validFrom, pass.validUntil)) {
                            (final from?, final until?) =>
                              '${traineeDay(from)}–${traineeDay(until)}',
                            _ => null,
                          },
                          topLine: false,
                          bottomLine: true,
                          trailing: StatusDot(
                            label: l10n.passStatusExpired,
                            tone: StatusTone.off,
                          ),
                        ),
                      ),
                ],
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(sp.page, sp.m, sp.page, sp.section),
            child: LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  // As wide as its label, at most half of the row; "Zaplanuj
                  // trening" takes the rest up to the page padding.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                    child: AppButton(
                      key: const Key('traineeWrite'),
                      label: l10n.traineesWrite,
                      icon: Icons.chat_bubble_outline,
                      large: true,
                      onPressed: widget.onWrite,
                    ),
                  ),
                  SizedBox(width: sp.s),
                  Expanded(
                    child: AppButton.primary(
                      key: const Key('traineePlan'),
                      label: l10n.traineePackagesPlan,
                      onPressed: widget.onPlan,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The selected pass, as on the client's Karnety: what it covers, the
/// entries left with the bar of entries and how long it is valid.
class _PassCard extends ConsumerWidget {
  const _PassCard(this.pass, {required this.today, required this.reserved});

  final TraineePass pass;

  /// The server's date, for the days left.
  final DateTime today;
  final int Function() reserved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final services = ref.watch(scheduleServiceTypesProvider).value;
    final names = [for (final id in pass.serviceTypeIds) ?services?[id]?.name];
    return Container(
      key: const Key('traineePassBlock'),
      padding: EdgeInsets.fromLTRB(sp.page, sp.section, sp.page, sp.xl - 2),
      decoration: BoxDecoration(border: Border(bottom: ct.hairline)),
      child: PassBalance(
        covers: names.isEmpty ? null : names.join(', '),
        total: pass.entriesTotal,
        remaining: pass.entriesRemaining,
        reserved: reserved,
        validity: switch (pass.validUntil) {
          final until? => l10n.passValidUntilShort(
            traineeDayWithDays(l10n, until, today),
          ),
          null => null,
        },
      ),
    );
  }
}

/// "NAJBLIŻSZY TRENING": the day and time with the room under it, and a way
/// to the training in the Grafik.
class _NextTraining extends StatelessWidget {
  const _NextTraining(this.next);

  final TraineeTraining? next;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final next = this.next;
    return Column(
      key: const Key('traineeNextTraining'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(l10n.traineeOverviewNext),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: sp.page),
          child: next == null
              ? Text(
                  l10n.traineeOverviewNoNext,
                  style: ct.text.body.copyWith(color: ct.colors.muted),
                )
              : LayoutBuilder(
                  builder: (context, box) => Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              traineeNextWhen(next.startsAt),
                              style: ct.text.rowTitle,
                            ),
                            if (next.roomNames.isNotEmpty)
                              Text(
                                next.roomNames.join(', '),
                                style: ct.text.meta,
                              ),
                          ],
                        ),
                      ),
                      SizedBox(width: sp.m),
                      // Flush with the page padding: no padding of its own,
                      // at most half of the row.
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                        child: TextButton(
                          key: const Key('traineeShowInCalendar'),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size(0, ct.sizes.buttonGhostHeight),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => context.go(
                            trainerScheduleLocation(
                              day: next.startsAt,
                              eventId: next.eventId,
                            ),
                          ),
                          child: Text(
                            l10n.traineeShowInCalendar,
                            textAlign: TextAlign.end,
                            style: ct.text.buttonGhost.copyWith(
                              color: ct.colors.ink,
                              decoration: TextDecoration.underline,
                              decorationColor: ct.colors.ink,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Without an active pass: a large title and who assigns one.
class _NoPass extends StatelessWidget {
  const _NoPass({required this.trainee, required this.lastExpired});

  final TraineeOverview trainee;
  final TraineePass? lastExpired;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final firstName = trainee.displayName.trim().split(RegExp(r'\s+')).first;
    final ended = lastExpired?.validUntil;
    return Container(
      key: const Key('traineeNoPackages'),
      padding: EdgeInsets.fromLTRB(sp.page, sp.section, sp.page, sp.xl - 2),
      decoration: BoxDecoration(border: Border(bottom: ct.hairline)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: sp.s,
        children: [
          Text(l10n.traineesNoActivePass, style: ct.text.pageTitle),
          Text(
            [
              trainee.availability == 'NO_QUALIFIED_SERVICES'
                  ? l10n.traineeOverviewNoQualifiedServices
                  : l10n.traineeNoPassText(firstName),
              if (ended != null) l10n.traineeNoPassLast(traineeDay(ended)),
            ].join(' '),
            style: ct.text.body.copyWith(color: ct.colors.muted),
          ),
        ],
      ),
    );
  }
}
