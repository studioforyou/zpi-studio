import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/presentation/widgets/schedule_calendar.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/trainer_personal_sheet.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

String traineeDate(DateTime value) => DateFormat('dd.MM.yyyy').format(value);

/// A personal session in the trainer's main schedule, alongside group classes.
class PersonalTrainingScheduleTile extends StatelessWidget {
  const PersonalTrainingScheduleTile({
    super.key,
    required this.training,
    required this.checkedAt,
    this.footer,
  });

  final TraineeTraining training;
  final DateTime checkedAt;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final cancelled = training.status == EventStatus.cancelled;
    final time =
        '${DateFormat('HH:mm').format(training.startsAt)}–${DateFormat('HH:mm').format(training.endsAt)}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showTraineeTraining(context, training, checkedAt),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                width: 6,
                color: scheduleEventColor(training, theme.colorScheme),
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 5,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final timeLabel = Text(
                      time,
                      style: theme.textTheme.labelLarge,
                    );
                    final nameLabel = Text(
                      training.customerName ?? l10n.traineeOverviewParticipant,
                      style: theme.textTheme.titleMedium?.copyWith(
                        decoration: cancelled
                            ? TextDecoration.lineThrough
                            : null,
                        color: cancelled ? theme.colorScheme.error : null,
                      ),
                    );
                    if (MediaQuery.textScalerOf(context).scale(14) > 18 &&
                        constraints.maxWidth < 320) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [timeLabel, nameLabel],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        timeLabel,
                        const SizedBox(width: 12),
                        Expanded(child: nameLabel),
                      ],
                    );
                  },
                ),
                Text(
                  [
                    l10n.eventKindPersonalTraining,
                    ...training.roomNames,
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
                TraineeTrainingState(training, checkedAt: checkedAt),
                ?footer,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class OverviewTag extends StatelessWidget {
  const OverviewTag(
    this.text, {
    this.color = Colors.grey,
    this.icon,
    super.key,
  });
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(8),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: color),
          ),
        ),
      ],
    ),
  );
}

class TraineeTrainingState extends StatelessWidget {
  const TraineeTrainingState(
    this.training, {
    required this.checkedAt,
    super.key,
  });
  final TraineeTraining training;
  final DateTime checkedAt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final future = training.endsAt.isAfter(checkedAt);
    final cancelled = training.status == EventStatus.cancelled;
    final disputed = training.settlementStatus == 'DISPUTED';
    final (fundingText, fundingColor) = switch (training.funding) {
      'PASS_CONSUMED'
          when training.settlementStatus == 'FINAL' &&
              !disputed &&
              !training.requiresAttention =>
        (l10n.traineeOverviewSettled, Colors.green),
      'PASS_CONSUMED' => (l10n.traineeOverviewConsumed, Colors.indigo),
      'PASS_RESERVED' => (l10n.traineeOverviewReserved, Colors.indigo),
      'PASS_RETURNED' => (l10n.traineeOverviewReturned, Colors.grey),
      'MAKEUP_USED' => (l10n.traineeOverviewMakeup, Colors.indigo),
      'NO_PASS' => (l10n.traineeOverviewOutsidePass, Colors.grey),
      _ => (l10n.traineeOverviewReview, Colors.deepOrange),
    };
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (cancelled)
          OverviewTag(
            l10n.eventStatusCancelled,
            color: Colors.red,
            icon: Icons.event_busy,
          )
        else if (future)
          OverviewTag(
            training.startsAt.isAfter(checkedAt)
                ? l10n.traineeOverviewPlanned
                : l10n.traineeOverviewInProgress,
            color: Colors.indigo,
            icon: Icons.event_outlined,
          )
        else ...[
          _Confirmation(
            l10n.traineeOverviewTrainer,
            training.trainerConfirmedAt != null,
          ),
          _Confirmation(
            l10n.traineeOverviewParticipant,
            training.clientConfirmedAt != null,
          ),
        ],
        if (disputed)
          OverviewTag(
            l10n.traineeOverviewDisputed,
            color: Colors.red,
            icon: Icons.error_outline,
          ),
        if (training.requiresAttention &&
            !disputed &&
            training.funding != 'INCONSISTENT')
          OverviewTag(
            l10n.traineeOverviewReview,
            color: Colors.deepOrange,
            icon: Icons.error_outline,
          ),
        OverviewTag(fundingText, color: fundingColor),
      ],
    );
  }
}

class _Confirmation extends StatelessWidget {
  const _Confirmation(this.label, this.confirmed);
  final String label;
  final bool confirmed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final meaning = confirmed
        ? l10n.traineeOverviewConfirmed
        : l10n.traineeOverviewWaiting;
    return Semantics(
      label: '$label: $meaning',
      child: Tooltip(
        message: '$label: $meaning',
        child: OverviewTag(
          label,
          color: confirmed ? Colors.green : Colors.deepOrange,
          icon: confirmed ? Icons.check_circle_outline : Icons.schedule,
        ),
      ),
    );
  }
}

/// What the marks of a personal training mean.
void showTraineeTrainingInfo(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  _showTraineeHelp(context, l10n.traineeOverviewTrainingHelp, [
    (l10n.traineeOverviewConfirmations, l10n.traineeOverviewConfirmationsHelp),
    (l10n.traineeOverviewAttention, l10n.traineeOverviewAttentionHelp),
    (l10n.traineeOverviewReview, l10n.traineeOverviewReviewHelp),
    (l10n.traineeOverviewDisputed, l10n.traineeOverviewDisputedHelp),
    (l10n.traineeOverviewSettled, l10n.traineeOverviewSettledHelp),
    (l10n.traineeOverviewReserved, l10n.traineeOverviewReservedHelp),
    (l10n.traineeOverviewConsumed, l10n.traineeOverviewConsumedHelp),
    (l10n.traineeOverviewReturned, l10n.traineeOverviewReturnedHelp),
    (l10n.traineeOverviewMakeup, l10n.traineeOverviewMakeupHelp),
    (l10n.traineeOverviewOutsidePass, l10n.traineeOverviewOutsidePassHelp),
  ]);
}

void _showTraineeHelp(
  BuildContext context,
  String title,
  List<(String, String)> entries,
) {
  final l10n = AppLocalizations.of(context);
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          for (final (label, explanation) in entries)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(label, style: Theme.of(context).textTheme.titleSmall),
                Text(explanation),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.traineeOverviewClose),
        ),
      ],
    ),
  );
}

/// Opens the sheet of a booked personal training (#281).
void showTraineeTraining(
  BuildContext context,
  TraineeTraining training,
  DateTime checkedAt,
) => showTrainerPersonalSheet(context, training, checkedAt);
