import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/trainer_personal_sheet.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

String traineeDate(DateTime value) => DateFormat('dd.MM.yyyy').format(value);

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
  showAppSheet<void>(
    context,
    builder: (context) {
      final ct = context.ct;
      final sp = ct.spacing;
      return AppSheet(
        title: title,
        titleSmall: true,
        children: [
          for (final (label, explanation) in entries)
            Padding(
              padding: EdgeInsets.only(top: sp.l),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: sp.xxs,
                children: [
                  Text(label, style: ct.text.rowTitle),
                  Text(explanation, style: ct.text.meta),
                ],
              ),
            ),
        ],
      );
    },
  );
}

/// Opens the sheet of a booked personal training (#281).
void showTraineeTraining(
  BuildContext context,
  TraineeTraining training,
  DateTime checkedAt,
) => showTrainerPersonalSheet(context, training, checkedAt);
