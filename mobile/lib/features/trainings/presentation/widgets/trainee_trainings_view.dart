import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_overview_widgets.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Where a personal training stands, as the right side of its row says.
enum TraineeTrainingState { planned, settled, disputed, review, cancelled }

/// Cancelled, disputed, still ahead ([now] decides), settled, or else to
/// be checked.
TraineeTrainingState traineeTrainingState(
  TraineeTraining training,
  DateTime now,
) {
  if (training.status == EventStatus.cancelled) {
    return TraineeTrainingState.cancelled;
  }
  if (training.settlementStatus == 'DISPUTED') {
    return TraineeTrainingState.disputed;
  }
  if (training.endsAt.isAfter(now)) return TraineeTrainingState.planned;
  if (training.settlementStatus == 'FINAL' && !training.requiresAttention) {
    return TraineeTrainingState.settled;
  }
  return TraineeTrainingState.review;
}

/// "Pt, 16:00": under the day of a row of the Historia tab.
String traineeHistoryWhen(DateTime at) {
  final day = DateFormat('EEE', 'pl').format(at).replaceAll('.', '');
  final capital = day.isEmpty ? day : day[0].toUpperCase() + day.substring(1);
  return '$capital, ${DateFormat('HH:mm').format(at)}';
}

/// The "Historia" tab of a trainee (#281): their personal trainings month by
/// month, like the client's Historia treningów.
class TraineeTrainingsView extends ConsumerStatefulWidget {
  const TraineeTrainingsView({
    super.key,
    required this.query,
    required this.today,
    required this.checkedAt,
    required this.onRefresh,
  });

  final TraineeOverviewQuery query;

  /// The month shown first.
  final DateTime today;

  /// The server's time: what is past and what is planned.
  final DateTime checkedAt;
  final Future<void> Function() onRefresh;

  @override
  ConsumerState<TraineeTrainingsView> createState() =>
      _TraineeTrainingsViewState();
}

class _TraineeTrainingsViewState extends ConsumerState<TraineeTrainingsView> {
  late DateTime _month = DateTime(widget.today.year, widget.today.month);

  ScheduleWindow get _window =>
      (from: _month, to: DateTime(_month.year, _month.month + 1));

  void _shift(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final provider = traineeCalendarProvider((
      scope: widget.query.scope,
      customerId: widget.query.customerId,
      window: _window,
    ));
    final result = ref.watch(provider);
    final trainings = [
      for (final event in result.value ?? const <ScheduleEvent>[])
        if (event is TraineeTraining) event,
    ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    final now = widget.checkedAt;
    // Only a training still ahead can wait for a substitute.
    final requests = trainings.any((t) => t.startsAt.isAfter(now))
        ? {
            for (final request
                in ref
                        .watch(
                          ownSubstitutionsProvider((
                            scope: widget.query.scope,
                            window: _window,
                          )),
                        )
                        .value ??
                    const <SubstitutionRequest>[])
              if (request.status == 'OPEN' || request.status == 'CLAIMED')
                request.eventId: request,
          }
        : const <String, SubstitutionRequest>{};
    int count(Set<TraineeTrainingState> states) => trainings
        .where(
          (training) => states.contains(traineeTrainingState(training, now)),
        )
        .length;
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: MonthNav(
              month: _month,
              previousTooltip: l10n.trainingHistoryPreviousMonth,
              nextTooltip: l10n.trainingHistoryNextMonth,
              onPrevious: () => _shift(-1),
              onNext: () => _shift(1),
            ),
          ),
          SliverToBoxAdapter(
            child: HistorySummaryBar(
              key: const Key('traineeTrainingsSummary'),
              cells: [
                (
                  '${count({TraineeTrainingState.settled})}',
                  l10n.traineeTrainingsSettled,
                ),
                (
                  '${count({TraineeTrainingState.disputed, TraineeTrainingState.review})}',
                  l10n.traineeTrainingsToClear,
                ),
                (
                  '${count({TraineeTrainingState.planned})}',
                  l10n.traineeTrainingsPlanned,
                ),
                (
                  '${count({TraineeTrainingState.cancelled})}',
                  l10n.traineeTrainingsCancelled,
                ),
              ],
            ),
          ),
          ...result.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: false,
            loading: () => [
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
            error: (_, _) => [
              SliverToBoxAdapter(
                child: ClientErrorState(
                  text: l10n.traineeTrainingsLoadError,
                  retryLabel: l10n.traineesRetry,
                  onRetry: () => ref.invalidate(provider),
                ),
              ),
            ],
            data: (_) => [
              if (trainings.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(context.ct.spacing.page),
                    child: Text(
                      l10n.traineeTrainingsEmpty,
                      style: context.ct.text.meta,
                    ),
                  ),
                )
              else
                SliverList.list(
                  children: [
                    for (final training in trainings)
                      _TrainingRow(
                        training,
                        request: requests[training.eventId],
                        checkedAt: now,
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrainingRow extends StatelessWidget {
  const _TrainingRow(
    this.training, {
    required this.request,
    required this.checkedAt,
  });

  final TraineeTraining training;
  final SubstitutionRequest? request;
  final DateTime checkedAt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (status, tone) = traineeTrainingStatus(l10n, training, checkedAt);
    return HistoryRow(
      key: Key('traineeTraining-${training.reservationId}'),
      startsAt: training.startsAt,
      when: traineeHistoryWhen(training.startsAt),
      title: training.name ?? l10n.eventKindPersonalTraining,
      titleMuted: training.status == EventStatus.cancelled,
      lines: [?traineeTrainingLine(l10n, training, request, checkedAt)],
      status: status,
      tone: tone,
      onTap: () => showTraineeTraining(context, training, checkedAt),
    );
  }
}

/// What the right side of a history row says; the only colour of the row
/// besides a substitution.
(String, StatusTone) traineeTrainingStatus(
  AppLocalizations l10n,
  TraineeTraining training,
  DateTime now,
) => switch (traineeTrainingState(training, now)) {
  TraineeTrainingState.cancelled => (
    l10n.traineeTrainingCancelled,
    StatusTone.off,
  ),
  TraineeTrainingState.disputed => (
    l10n.traineeOverviewDisputed,
    StatusTone.warning,
  ),
  TraineeTrainingState.planned => (
    l10n.traineeOverviewPlanned,
    StatusTone.scheduled,
  ),
  TraineeTrainingState.settled => (l10n.traineeOverviewSettled, StatusTone.ok),
  TraineeTrainingState.review => (
    l10n.traineeOverviewReview,
    StatusTone.warning,
  ),
};

/// The line under the title, only when there is something to know: a
/// substitution in orange, as in the Grafik; the dispute or a missing
/// confirmation in muted. A settled training has none.
HistoryLine? traineeTrainingLine(
  AppLocalizations l10n,
  TraineeTraining training,
  SubstitutionRequest? request,
  DateTime now,
) {
  if (training.status == EventStatus.cancelled) return null;
  if (request != null) {
    return (
      text: request.status == 'OPEN'
          ? l10n.trainerScheduleRequestOpen
          : switch (request.substituteTrainer) {
              final trainer? => l10n.trainerScheduleRequestClaimedBy(trainer),
              null => l10n.trainerScheduleRequestClaimed,
            },
      warning: true,
    );
  }
  return switch (traineeTrainingState(training, now)) {
    TraineeTrainingState.disputed => (
      text: l10n.traineeTrainingsDisputed,
      warning: false,
    ),
    TraineeTrainingState.review when training.trainerConfirmedAt == null => (
      text: l10n.traineeTrainingsYourConfirmation,
      warning: false,
    ),
    TraineeTrainingState.review when training.clientConfirmedAt == null => (
      text: l10n.traineeTrainingsClientConfirmation,
      warning: false,
    ),
    _ => null,
  };
}
