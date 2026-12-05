import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/communication/presentation/chat_format.dart';
import 'package:mobile/features/communication/presentation/messages_screen.dart';
import 'package:mobile/features/passes/presentation/pass_entries.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/presentation/reschedule_event_screen.dart';
import 'package:mobile/features/schedule/presentation/widgets/substitution_widgets.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/widgets/group_class_widgets.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_overview_widgets.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Opens the sheet of a booked personal training, from the schedule or a
/// trainee's overview (#281). [checkedAt] is when the server read its state.
Future<void> showTrainerPersonalSheet(
  BuildContext context,
  TraineeTraining training,
  DateTime checkedAt,
) => showAppSheet<void>(
  context,
  builder: (_) => EarlierLayouts.off(
    child: TrainerPersonalSheet(training: training, checkedAt: checkedAt),
  ),
);

/// A booked personal training: when and where, the trainee's pass, how it
/// stands with the settlement, and what the trainer can do with it.
class TrainerPersonalSheet extends ConsumerStatefulWidget {
  const TrainerPersonalSheet({
    super.key,
    required this.training,
    required this.checkedAt,
  });

  final TraineeTraining training;
  final DateTime checkedAt;

  @override
  ConsumerState<TrainerPersonalSheet> createState() =>
      _TrainerPersonalSheetState();
}

class _TrainerPersonalSheetState extends ConsumerState<TrainerPersonalSheet> {
  static final _time = DateFormat('HH:mm');

  /// Loading the event to move, or opening the conversation.
  bool _busy = false;

  /// Why the last action failed.
  String? _error;

  TraineeTraining get _training => widget.training;

  bool get _cancelled => _training.status == EventStatus.cancelled;

  bool get _past => !_training.endsAt.isAfter(widget.checkedAt);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final training = _training;
    final scope = trainerOverviewScope(ref.watch(authControllerProvider));
    return AppSheet(
      kicker: l10n.eventKindPersonalTraining,
      title: training.customerName ?? l10n.traineeOverviewParticipant,
      children: [
        if (_cancelled)
          ChangeStrip(l10n.eventStatusCancelled)
        else
          SubstitutionStrip(event: training),
        _facts(l10n),
        if (training.requiresAttention)
          SheetWarning(
            _attentionReason(l10n),
            key: const Key('trainerPersonalAttention'),
          ),
        _PassBlock(training: training, scope: scope),
        if (_error case final error?)
          Padding(
            padding: EdgeInsets.only(top: ct.spacing.s),
            child: Text(
              error,
              key: const Key('trainerPersonalError'),
              style: ct.text.meta.copyWith(color: ct.colors.orangeText),
            ),
          ),
        ..._actions(l10n, scope),
      ],
    );
  }

  Widget _facts(AppLocalizations l10n) {
    final training = _training;
    final (status, tone) = _status(l10n);
    String confirmed(String who, DateTime? at) =>
        l10n.trainerPersonalConfirmation(
          who,
          at == null
              ? l10n.traineeOverviewWaiting
              : l10n.traineeOverviewConfirmed,
        );
    return SheetKeyValues(
      entries: [
        SheetKeyValues.text(
          l10n.trainerClassDate,
          classDate(training.startsAt),
        ),
        SheetKeyValues.text(
          l10n.trainerClassTime,
          '${_time.format(training.startsAt)}–'
          '${_time.format(training.endsAt)}',
        ),
        SheetKeyValues.text(
          l10n.classesRoom,
          training.roomNames.isEmpty
              ? l10n.classesRoomPending
              : training.roomNames.join(', '),
        ),
        (
          l10n.trainerClassStatus,
          StatusDot(
            key: const Key('trainerPersonalStatus'),
            label: status,
            tone: tone,
          ),
        ),
        if (_past && !_cancelled)
          SheetKeyValues.text(
            l10n.trainerPersonalConfirmations,
            [
              confirmed(
                l10n.traineeOverviewTrainer,
                training.trainerConfirmedAt,
              ),
              confirmed(
                l10n.traineeOverviewParticipant,
                training.clientConfirmedAt,
              ),
            ].join('\n'),
          ),
        SheetKeyValues.text(l10n.trainerPersonalEntry, _funding(l10n)),
      ],
    );
  }

  /// The settlement: settled, not settled from the pass, or disputed by the
  /// client; before it ends, planned or running.
  (String, StatusTone) _status(AppLocalizations l10n) {
    final training = _training;
    if (_cancelled) return (l10n.eventStatusCancelled, StatusTone.off);
    if (training.settlementStatus == 'DISPUTED') {
      return (l10n.trainerScheduleDisputed, StatusTone.warning);
    }
    if (!_past) {
      return training.startsAt.isAfter(widget.checkedAt)
          ? (l10n.traineeOverviewPlanned, StatusTone.scheduled)
          : (l10n.traineeOverviewInProgress, StatusTone.scheduled);
    }
    if (training.settlementStatus == 'FINAL' && !training.requiresAttention) {
      return (l10n.traineeOverviewSettled, StatusTone.ok);
    }
    return (l10n.trainerScheduleNotSettled, StatusTone.warning);
  }

  /// What happened to the entry of the pass.
  String _funding(AppLocalizations l10n) => switch (_training.funding) {
    'PASS_CONSUMED' => l10n.traineeOverviewConsumed,
    'PASS_RESERVED' => l10n.traineeOverviewReserved,
    'PASS_RETURNED' => l10n.traineeOverviewReturned,
    'MAKEUP_USED' => l10n.traineeOverviewMakeup,
    'NO_PASS' => l10n.traineeOverviewOutsidePass,
    _ => l10n.traineeOverviewReview,
  };

  /// Why the training needs the trainer's attention.
  String _attentionReason(AppLocalizations l10n) {
    final training = _training;
    final reasons = [
      if (training.settlementStatus == 'DISPUTED')
        l10n.traineeOverviewDisputedHelp,
      if (training.funding == 'INCONSISTENT')
        l10n.traineeOverviewInconsistentHelp,
      if (!_cancelled && _past) ...[
        if (training.trainerConfirmedAt == null)
          l10n.traineeOverviewMissingTrainer,
        if (training.settlementStatus != 'FINAL' &&
            training.settlementStatus != 'DISPUTED')
          l10n.traineeOverviewSettlementOpen,
      ],
    ];
    return reasons.isEmpty ? l10n.traineeOverviewReviewHelp : reasons.join(' ');
  }

  List<Widget> _actions(AppLocalizations l10n, TrainerOverviewScope? scope) {
    final training = _training;
    final customerId = training.customerId;
    final router = GoRouter.maybeOf(context);
    final traineeOpen =
        customerId != null &&
        router?.routerDelegate.currentConfiguration.uri.path ==
            trainerTraineeLocation(customerId);
    final rows = <Widget>[
      if (canReschedule(training, scope?.staffId))
        AppRow(
          key: const Key('trainerPersonalReschedule'),
          title: l10n.rescheduleTitle,
          horizontalPadding: 0,
          trailing: _busy ? _spinner() : null,
          onTap: _busy ? null : _reschedule,
        ),
      if (!_cancelled) SubstitutionActionRow(event: training),
      if (customerId != null && router != null) ...[
        AppRow(
          key: const Key('trainerPersonalWrite'),
          title: l10n.trainerPersonalWrite,
          horizontalPadding: 0,
          onTap: _busy ? null : () => _write(customerId),
        ),
        if (!traineeOpen)
          AppRow(
            key: const Key('trainerPersonalTrainee'),
            title: l10n.trainerPersonalOpenTrainee,
            horizontalPadding: 0,
            onTap: () {
              Navigator.of(context).pop();
              router.push(trainerTraineeLocation(customerId));
            },
          ),
      ],
      AppRow(
        key: const Key('trainerPersonalLegend'),
        title: l10n.traineeOverviewTrainingHelp,
        horizontalPadding: 0,
        onTap: () => showTraineeTrainingInfo(context),
      ),
    ];
    return [
      SizedBox(height: context.ct.spacing.section),
      ...rows,
      // The hairline under the last row.
      Container(
        decoration: BoxDecoration(border: Border(top: context.ct.hairline)),
      ),
    ];
  }

  Widget _spinner() {
    final ct = context.ct;
    return SizedBox.square(
      dimension: ct.sizes.icon,
      child: const CircularProgressIndicator(strokeWidth: 2),
    );
  }

  /// Loads the current event, so that the change is based on its latest
  /// version and rooms, and opens the new time form; a saved change closes
  /// the sheet and refreshes the lists.
  Future<void> _reschedule() async {
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final container = ProviderScope.containerOf(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final ScheduleEvent event;
    try {
      event = await ref
          .read(scheduleApiProvider)
          .fetchOwnEvent(_training.eventId);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = l10n.rescheduleLoadError;
      });
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final moved = await navigator.push<ScheduleEvent>(
      MaterialPageRoute(
        builder: (_) =>
            RescheduleEventScreen(event: event, participantCount: 1),
      ),
    );
    if (moved == null) return;
    container
      ..invalidate(ownScheduleEventProvider)
      ..invalidate(ownScheduleProvider)
      ..invalidate(ownPersonalTrainingsProvider)
      ..invalidate(trainerScheduleEventsProvider)
      ..invalidate(traineeOverviewsProvider)
      ..invalidate(traineeOverviewProvider)
      ..invalidate(traineeCalendarProvider);
    if (mounted) navigator.pop();
    messenger?.showSnackBar(SnackBar(content: Text(l10n.rescheduleSaved)));
  }

  /// Opens the conversation with the trainee, creating it if needed.
  Future<void> _write(String customerId) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final conversation = await ref
          .read(conversationsApiProvider)
          .startWithTrainee(customerId);
      if (!mounted) return;
      setState(() => _busy = false);
      await context.push(
        conversationLocation(AppRole.trainer, conversation.id),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is ApiException && e.statusCode == 422
            ? l10n.messagesNoAccount
            : messagesErrorMessage(e, l10n);
      });
    }
  }
}

/// The trainee's pass the training is paid from: its name, the entries left
/// and, when the server sends the total, the entry bar. Without a pass, a
/// strip says so.
class _PassBlock extends ConsumerWidget {
  const _PassBlock({required this.training, required this.scope});

  final TraineeTraining training;
  final TrainerOverviewScope? scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final passId = training.passId;
    if (passId == null) {
      return Padding(
        padding: EdgeInsets.only(top: sp.section),
        child: InfoStrip(
          key: const Key('trainerPersonalNoPass'),
          text: l10n.trainerPersonalNoPass,
          horizontalPadding: sp.m,
        ),
      );
    }
    final customerId = training.customerId;
    final scope = this.scope;
    final pass = scope == null || customerId == null
        ? null
        : ref
              .watch(
                traineeOverviewProvider((scope: scope, customerId: customerId)),
              )
              .value
              ?.trainee
              .passes
              .where((pass) => pass.id == passId)
              .firstOrNull;
    final remaining = pass?.entriesRemaining;
    final total = pass?.entriesTotal;
    return Container(
      key: const Key('trainerPersonalPass'),
      margin: EdgeInsets.only(top: sp.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.traineeOverviewPackage, style: ct.text.lineLabel),
          SizedBox(height: sp.xxs),
          Text(
            pass?.productName ?? training.passName ?? '',
            style: ct.text.rowTitle,
          ),
          if (pass != null)
            Text(
              remaining == null
                  ? l10n.passEntriesUnlimited
                  : l10n.trainerPersonalPassLeft(remaining),
              style: ct.text.meta,
            ),
          if (remaining != null &&
              total != null &&
              total > 0 &&
              total <= ct.sizes.entryBarMaxSegments) ...[
            SizedBox(height: sp.s),
            Row(
              children: [
                Expanded(
                  child: PassEntryBar(
                    used: math.max(total - remaining, 0),
                    reserved: 0,
                    free: math.min(remaining, total),
                  ),
                ),
                SizedBox(width: sp.s),
                Text(
                  l10n.trainerPersonalPassOf(remaining, total),
                  style: ct.text.meta,
                ),
              ],
            ),
          ] else if (remaining != null && total != null)
            Text(
              l10n.trainerPersonalPassOf(remaining, total),
              style: ct.text.meta,
            ),
        ],
      ),
    );
  }
}
