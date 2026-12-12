import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/communication/presentation/messages_screen.dart';
import 'package:mobile/features/communication/presentation/new_group_chat_screen.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/presentation/reschedule_event_screen.dart';
import 'package:mobile/features/schedule/presentation/event_kind_label.dart';
import 'package:mobile/features/schedule/presentation/widgets/add_to_calendar.dart';
import 'package:mobile/features/schedule/presentation/widgets/substitution_widgets.dart';
import 'package:mobile/features/trainings/data/event_participants_api.dart';
import 'package:mobile/features/trainings/presentation/add_class_participants_screen.dart';
import 'package:mobile/features/trainings/presentation/widgets/attendance_row.dart';
import 'package:mobile/features/trainings/presentation/widgets/group_class_widgets.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Opens the sheet of one of the trainer's events from the schedule (#281).
Future<void> showTrainerClassSheet(
  BuildContext context, {
  required String eventId,
}) => showAppSheet<void>(
  context,
  builder: (_) => TrainerClassSheet(eventId: eventId),
);

/// One of the trainer's events: when and where, who comes and their
/// attendance, and what the trainer can do with it: add clients, write to
/// the group, move it, ask for a substitution and mark it as held.
class TrainerClassSheet extends ConsumerWidget {
  const TrainerClassSheet({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(authControllerProvider)) {
      Authenticated(:final session) => _ClassSheet(
        key: ValueKey(session.accountId),
        query: (accountId: session.accountId, eventId: eventId),
        staffId: session.staffProfileId,
      ),
      _ => const AppSheet(children: []),
    };
  }
}

class _ClassSheet extends ConsumerStatefulWidget {
  const _ClassSheet({super.key, required this.query, required this.staffId});

  final EventParticipantsQuery query;

  /// The signed-in trainer, to tell what they can change.
  final String? staffId;

  @override
  ConsumerState<_ClassSheet> createState() => _ClassSheetState();
}

class _ClassSheetState extends ConsumerState<_ClassSheet> {
  static final _time = DateFormat('HH:mm');

  /// Marks shown before the server confirms them, by reservation.
  final _pending = <String, Attendance>{};
  bool _completing = false;

  /// Why the last change of the attendance failed.
  String? _error;

  /// What the last action did ("Termin zmieniony…").
  String? _notice;

  EventParticipantsQuery get _query => widget.query;

  void _retry() {
    ref.invalidate(ownScheduleEventProvider(_query));
    ref.invalidate(eventAttendanceProvider(_query));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ref
        .watch(ownScheduleEventProvider(_query))
        .when(
          skipLoadingOnRefresh: true,
          loading: () => AppSheet(
            children: [
              Padding(
                padding: EdgeInsets.all(context.ct.spacing.xl),
                child: const Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
          error: (_, _) => AppSheet(
            children: [
              ClientErrorState(
                text: l10n.rescheduleLoadError,
                retryLabel: l10n.scheduleRetryButton,
                onRetry: _retry,
                scrollable: false,
              ),
            ],
          ),
          data: _sheet,
        );
  }

  Widget _sheet(ScheduleEvent event) {
    final l10n = AppLocalizations.of(context);
    final cancelled = event.status == EventStatus.cancelled;
    final consultation = event.kind == EventKind.consultation;
    final attendance = consultation
        ? null
        : ref.watch(eventAttendanceProvider(_query));
    final sheet = attendance?.value;
    final canComplete =
        sheet != null &&
        sheet.markingOpen &&
        sheet.eventStatus != EventStatus.completed &&
        sheet.eventStatus != EventStatus.cancelled;
    return AppSheet(
      kicker: _kicker(l10n, event),
      title: event.name ?? eventKindLabel(l10n, event.kind),
      footer: canComplete
          ? AppButton.primary(
              key: const Key('trainerClassComplete'),
              label: l10n.attendanceComplete,
              loading: _completing,
              onPressed: _completing || _pending.isNotEmpty
                  ? null
                  : () => _complete(sheet),
            )
          : null,
      children: [
        if (_notice case final notice?) SheetHint(notice),
        if (cancelled)
          ChangeStrip(l10n.eventStatusCancelled)
        else ...[
          for (final change in _changes(l10n, event)) ChangeStrip(change),
          SubstitutionStrip(event: event),
        ],
        _facts(l10n, event, sheet),
        if (attendance != null) _participants(l10n, event, attendance),
        ..._actions(l10n, event),
      ],
    );
  }

  String _kicker(AppLocalizations l10n, ScheduleEvent event) {
    final kind = eventKindLabel(l10n, event.kind);
    final service = event.serviceTypeName;
    return service == null || service == event.name || service == kind
        ? kind
        : '$kind · $service';
  }

  /// How this occurrence differs from its series.
  List<String> _changes(AppLocalizations l10n, ScheduleEvent event) {
    final change = event.seriesChange;
    if (change == null) return const [];
    final leads = event.staff.any(
      (person) => person.isLead && person.staffId == widget.staffId,
    );
    return [
      if (change.usualStartsAt case final usual?)
        l10n.trainerScheduleRescheduled(
          DateFormat(
            DateUtils.isSameDay(usual, event.startsAt)
                ? 'HH:mm'
                : 'EEE d.MM HH:mm',
            'pl',
          ).format(usual),
        ),
      if (change.usualInstructors case final usual?
          when usual.isNotEmpty && leads)
        l10n.changeStandIn(usual.join(', ')),
      if (change.usualRooms case final rooms? when rooms.isNotEmpty)
        l10n.classesChangeRoom(rooms.join(', ')),
    ];
  }

  Widget _facts(
    AppLocalizations l10n,
    ScheduleEvent event,
    EventAttendance? sheet,
  ) {
    String names({required bool lead}) => event.staff
        .where((person) => person.isLead == lead && person.displayName != null)
        .map((person) => person.displayName!)
        .join(', ');
    final leads = names(lead: true);
    final assistants = names(lead: false);
    final booked = sheet?.participants.length ?? event.participantCount;
    final capacity = event.capacity;
    return SheetKeyValues(
      entries: [
        SheetKeyValues.text(l10n.trainerClassDate, classDate(event.startsAt)),
        SheetKeyValues.text(
          l10n.trainerClassTime,
          '${_time.format(event.startsAt)}–${_time.format(event.endsAt)}',
        ),
        SheetKeyValues.text(
          l10n.classesRoom,
          event.roomNames.isEmpty
              ? l10n.classesRoomPending
              : event.roomNames.join(', '),
        ),
        SheetKeyValues.text(
          l10n.trainerClassLeads,
          leads.isEmpty ? l10n.classesInstructorPending : leads,
        ),
        if (assistants.isNotEmpty)
          SheetKeyValues.text(l10n.trainerClassAssistants, assistants),
        if (event.kind != EventKind.consultation && booked != null)
          SheetKeyValues.text(
            l10n.classesPlacesLabel,
            capacity == null
                ? l10n.trainerClassPlacesNoLimit(booked)
                : l10n.trainerClassPlaces(booked, capacity),
          ),
        if (event.status == EventStatus.completed)
          SheetKeyValues.text(
            l10n.trainerClassStatus,
            l10n.eventStatusCompleted,
          ),
      ],
    );
  }

  Widget _participants(
    AppLocalizations l10n,
    ScheduleEvent event,
    AsyncValue<EventAttendance> attendance,
  ) {
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final count = attendance.value?.participants.length;
    return Container(
      margin: EdgeInsets.only(top: sp.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              count == null || count == 0
                  ? l10n.classesParticipants
                  : '${l10n.classesParticipants} · $count',
              style: ct.text.lineLabel,
            ),
          ),
          SizedBox(height: sp.xs),
          attendance.when(
            skipLoadingOnRefresh: true,
            loading: () => Padding(
              padding: EdgeInsets.symmetric(vertical: sp.s),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SizedBox.square(
                  dimension: ct.sizes.icon,
                  child: const CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (_, _) => Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.classesParticipantsError,
                    style: ct.text.meta.copyWith(color: c.muted),
                  ),
                ),
                AppButton.ghost(
                  label: l10n.scheduleRetryButton,
                  onPressed: () =>
                      ref.invalidate(eventAttendanceProvider(_query)),
                ),
              ],
            ),
            data: (sheet) => _attendance(l10n, event, sheet),
          ),
        ],
      ),
    );
  }

  Widget _attendance(
    AppLocalizations l10n,
    ScheduleEvent event,
    EventAttendance sheet,
  ) {
    final ct = context.ct;
    final c = ct.colors;
    final cancelled = sheet.eventStatus == EventStatus.cancelled;
    final editable = sheet.markingOpen && !cancelled && !_completing;
    final started = !DateTime.now().isBefore(sheet.markingOpensAt);
    final hint = switch (sheet) {
      _ when cancelled => null,
      EventAttendance(markingOpen: true) => l10n.trainerClassAttendanceUntil(
        _closing(sheet.markingClosesAt),
      ),
      _ when !started => l10n.trainerClassAttendanceNotYet,
      _ => l10n.trainerClassAttendanceStudio,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sheet.participants.isEmpty)
          Text(
            l10n.trainerEventParticipantsEmpty,
            style: ct.text.meta.copyWith(color: c.muted),
          )
        else ...[
          for (final participant in sheet.participants)
            AttendanceRow(
              key: ValueKey(participant.reservationId),
              name: participant.displayName,
              description: _describe(l10n, participant, event.startsAt),
              attendance:
                  _pending[participant.reservationId] ?? participant.attendance,
              onChanged: editable
                  ? (attendance) => _mark(participant, attendance)
                  : null,
            ),
          if (started && !cancelled)
            SheetWarning(
              l10n.attendanceSummary(
                sheet.count(Attendance.present),
                sheet.count(Attendance.absent),
                sheet.count(Attendance.unmarked),
              ),
            ),
        ],
        if (_error case final error?)
          Padding(
            padding: EdgeInsets.only(top: ct.spacing.s),
            child: Text(
              error,
              key: const Key('trainerClassAttendanceError'),
              style: ct.text.meta.copyWith(color: c.orangeText),
            ),
          ),
        if (hint != null) SheetWarning(hint),
      ],
    );
  }

  /// "21:00" on the day itself, with the day otherwise.
  String _closing(DateTime closesAt) => DateFormat(
    DateUtils.isSameDay(closesAt, DateTime.now()) ? 'HH:mm' : 'EEE d.MM HH:mm',
    'pl',
  ).format(closesAt);

  static String? _describe(
    AppLocalizations l10n,
    EventParticipant participant,
    DateTime day,
  ) {
    final age = participant.ageOn(day);
    final details = [
      if (participant.isChild) l10n.traineesChild,
      if (age != null) l10n.trainerEventParticipantAge(age),
    ];
    return details.isEmpty ? null : details.join(' · ');
  }

  List<Widget> _actions(AppLocalizations l10n, ScheduleEvent event) {
    final now = DateTime.now();
    final scheduled = event.status == EventStatus.scheduled;
    final group =
        event.kind == EventKind.groupClass || event.kind == EventKind.workshop;
    final rows = <Widget>[
      // Clients can be added until the class starts; the backend decides.
      if (event.kind == EventKind.groupClass &&
          scheduled &&
          now.isBefore(event.startsAt))
        AppRow(
          key: const Key('trainerClassAddClient'),
          title: l10n.classBookingAdd,
          horizontalPadding: 0,
          onTap: _addParticipants,
        ),
      if (group && scheduled && now.isBefore(event.endsAt))
        AppRow(
          key: const Key('trainerClassWriteGroup'),
          title: l10n.trainerClassWriteGroup,
          horizontalPadding: 0,
          onTap: () => _writeToGroup(event),
        ),
      if (canReschedule(event, widget.staffId, now: now))
        AppRow(
          key: const Key('trainerEventEdit'),
          title: l10n.rescheduleTitle,
          horizontalPadding: 0,
          onTap: () => _reschedule(event),
        ),
      if (event.kind != EventKind.consultation)
        SubstitutionActionRow(event: event),
      if (canAddToDeviceCalendar(event))
        AppRow(
          key: const Key('addToCalendarButton'),
          title: l10n.eventAddToCalendar,
          horizontalPadding: 0,
          onTap: () => addToDeviceCalendar(context, ref, event),
        ),
    ];
    if (rows.isEmpty) return const [];
    return [
      SizedBox(height: context.ct.spacing.section),
      ...rows,
      // The hairline under the last row.
      Container(
        decoration: BoxDecoration(border: Border(top: context.ct.hairline)),
      ),
    ];
  }

  void _addParticipants() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AddClassParticipantsScreen(query: _query),
      ),
    );
  }

  Future<void> _writeToGroup(ScheduleEvent event) async {
    final conversationId = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => NewGroupChatScreen(eventId: event.id)),
    );
    if (conversationId == null || !mounted) return;
    ref.invalidate(conversationsProvider(_query.accountId));
    await context.push(conversationLocation(AppRole.trainer, conversationId));
  }

  /// Opens the new time form; a saved change reloads the event.
  Future<void> _reschedule(ScheduleEvent event) async {
    final l10n = AppLocalizations.of(context);
    final participants = ref
        .read(eventAttendanceProvider(_query))
        .value
        ?.participants
        .length;
    final moved = await Navigator.of(context).push<ScheduleEvent>(
      MaterialPageRoute(
        builder: (_) =>
            RescheduleEventScreen(event: event, participantCount: participants),
      ),
    );
    if (moved == null || !mounted) return;
    setState(() => _notice = l10n.rescheduleSaved);
    ref.invalidate(ownScheduleEventProvider(_query));
    ref.invalidate(eventAttendanceProvider(_query));
  }

  /// Saves one mark at once; it shows while saving and goes back when the
  /// server refuses it.
  Future<void> _mark(
    EventParticipant participant,
    Attendance attendance,
  ) async {
    final id = participant.reservationId;
    if (_pending.containsKey(id) || participant.attendance == attendance) {
      return;
    }
    setState(() {
      _pending[id] = attendance;
      _error = null;
      _notice = null;
    });
    final provider = eventAttendanceProvider(_query);
    try {
      await ref.read(provider.notifier).mark(id, attendance);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _message(error));
      // The sheet may be out of date: load it again.
      ref.invalidate(provider);
    } finally {
      if (mounted) setState(() => _pending.remove(id));
    }
  }

  Future<void> _complete(EventAttendance sheet) async {
    final l10n = AppLocalizations.of(context);
    final unmarked = sheet.count(Attendance.unmarked);
    final confirmed = await showAppSheet<bool>(
      context,
      builder: (context) => AppSheet(
        title: l10n.attendanceCompleteTitle,
        titleSmall: true,
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppButton.primary(
              key: const Key('trainerClassCompleteConfirm'),
              label: l10n.attendanceCompleteConfirm,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            AppButton.ghost(
              label: l10n.classesDismiss,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
        children: [
          if (unmarked > 0)
            SheetWarning(l10n.attendanceCompleteUnmarked(unmarked)),
          SheetWarning(
            l10n.attendanceCompleteChanges(_closing(sheet.markingClosesAt)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _completing = true;
      _error = null;
      _notice = null;
    });
    final provider = eventAttendanceProvider(_query);
    try {
      await ref.read(provider.notifier).complete();
      if (!mounted) return;
      setState(() => _notice = l10n.attendanceCompleted);
      // The event's status and the schedule show that it was held.
      ref.invalidate(ownScheduleEventProvider(_query));
      ref.invalidate(ownScheduleProvider);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _message(error));
      ref.invalidate(provider);
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  String _message(Object error) {
    final l10n = AppLocalizations.of(context);
    return switch (error) {
      AttendanceException(code: 'ATTENDANCE_CLOSED') => l10n.attendanceClosed,
      AttendanceException(code: 'ATTENDANCE_NOT_OPEN') =>
        l10n.attendanceNotOpen,
      AttendanceException(code: 'EVENT_CANCELLED') =>
        l10n.attendanceEventCancelled,
      AttendanceException(code: 'RESERVATION_NOT_ACTIVE') =>
        l10n.attendanceReservationCancelled,
      _ => l10n.attendanceSaveFailed,
    };
  }
}
