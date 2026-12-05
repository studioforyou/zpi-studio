import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/schedule/data/class_planning_api.dart';
import 'package:mobile/features/schedule/data/reschedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/presentation/plan_messages.dart';
import 'package:mobile/features/schedule/presentation/widgets/plan_preview_section.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Whether the signed-in trainer [staffId] may move [event] to another time:
/// a scheduled class, workshop or personal training they lead that has not
/// started yet. The backend has the final say.
bool canReschedule(ScheduleEvent event, String? staffId, {DateTime? now}) =>
    staffId != null &&
    event.status == EventStatus.scheduled &&
    const {
      EventKind.groupClass,
      EventKind.personalTraining,
      EventKind.workshop,
    }.contains(event.kind) &&
    event.staff.any((person) => person.isLead && person.staffId == staffId) &&
    (now ?? DateTime.now()).isBefore(event.startsAt);

/// "Zmień termin" (#281): moves one occurrence the trainer leads to another
/// day, time, length or room. Every change is checked against the schedule
/// before it can be saved; saving asks for a confirmation and returns the
/// moved event.
class RescheduleEventScreen extends ConsumerStatefulWidget {
  const RescheduleEventScreen({
    required this.event,
    this.participantCount,
    this.today,
    super.key,
  });

  final ScheduleEvent event;

  /// How many participants will be told, when known.
  final int? participantCount;

  /// The first day the event can move to; the device's date by default.
  final DateTime? today;

  @override
  ConsumerState<RescheduleEventScreen> createState() =>
      _RescheduleEventScreenState();
}

class _RescheduleEventScreenState extends ConsumerState<RescheduleEventScreen> {
  static final _clock = DateFormat('HH:mm');

  late DateTime _day;
  late TimeOfDay _time;
  late int _minutes;

  /// The chosen room, or `null` to keep the event's rooms.
  String? _roomId;
  Timer? _timer;
  int _revision = 0;
  bool _loading = false;
  bool _saving = false;
  PlanPreview? _preview;
  Object? _error;
  Object? _saveError;

  ScheduleEvent get _event => widget.event;

  DateTime get _today {
    final today = widget.today ?? DateTime.now();
    return DateTime(today.year, today.month, today.day);
  }

  @override
  void initState() {
    super.initState();
    final start = _event.startsAt;
    _day = DateTime(start.year, start.month, start.day);
    _time = TimeOfDay.fromDateTime(start);
    _minutes = _event.endsAt.difference(start).inMinutes;
    _roomId = _event.roomIds.length == 1 ? _event.roomIds.single : null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  ReschedulePlan get _plan {
    final start = DateTime(
      _day.year,
      _day.month,
      _day.day,
      _time.hour,
      _time.minute,
    );
    final room = _roomId;
    final keepRooms =
        room == null ||
        (_event.roomIds.length == 1 && _event.roomIds.single == room);
    return ReschedulePlan(
      version: _event.eventVersion,
      startsAt: start,
      endsAt: start.add(Duration(minutes: _minutes)),
      roomId: keepRooms ? null : room,
    );
  }

  bool _unchanged(ReschedulePlan plan) =>
      plan.roomId == null &&
      plan.startsAt.isAtSameMomentAs(_event.startsAt) &&
      plan.endsAt.isAtSameMomentAs(_event.endsAt);

  void _changed(VoidCallback change) {
    _timer?.cancel();
    // Invalidate in-flight responses immediately, including during the debounce.
    final revision = ++_revision;
    setState(() {
      change();
      _preview = null;
      _error = null;
      _saveError = null;
      _loading = !_unchanged(_plan);
    });
    final plan = _plan;
    if (!_unchanged(plan)) {
      _timer = Timer(
        const Duration(milliseconds: 400),
        () => _check(plan, revision),
      );
    }
  }

  Future<void> _check(ReschedulePlan plan, int revision) async {
    try {
      final preview = await ref
          .read(rescheduleApiProvider)
          .preview(_event.id, plan);
      if (!mounted || revision != _revision) return;
      setState(() {
        _preview = preview;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  bool get _canSave {
    final plan = _plan;
    final preview = _preview;
    return !_saving &&
        !_loading &&
        !_unchanged(plan) &&
        preview != null &&
        preview.conflictCount == 0 &&
        preview.occurrences.isNotEmpty &&
        !preview.occurrences.any((o) => o.excluded || o.hasBlockingIssue);
  }

  Future<void> _save(List<PlanningRoom> rooms) async {
    final plan = _plan;
    if (!_canSave) return;
    final confirmed = await _confirm(plan, rooms);
    if (!mounted || confirmed != true) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final event = await ref
          .read(rescheduleApiProvider)
          .reschedule(_event.id, plan);
      if (!mounted) return;
      ref.invalidate(ownScheduleProvider);
      Navigator.of(context).pop(event);
    } catch (e) {
      if (!mounted) return;
      final stale =
          e is PlanRejectedException &&
          (e.code == 'VERSION_CONFLICT' || e.code == 'EVENT_NOT_EDITABLE');
      setState(() {
        _saving = false;
        _saveError = e;
        _preview = null;
        _loading = !stale;
      });
      // A free preview does not reserve the slot; recheck after a concurrent
      // change, unless the event itself changed and must be reloaded first.
      if (!stale) await _check(plan, ++_revision);
    }
  }

  String? _roomName(String? roomId, List<PlanningRoom> rooms) => roomId == null
      ? _event.roomNames.join(', ')
      : rooms.where((room) => room.id == roomId).map((r) => r.name).firstOrNull;

  Future<bool?> _confirm(ReschedulePlan plan, List<PlanningRoom> rooms) {
    final l10n = AppLocalizations.of(context);
    final count = widget.participantCount;
    return showAppSheet<bool>(
      context,
      builder: (context) {
        final ct = context.ct;
        return AppSheet(
          kicker: _event.name,
          title: l10n.rescheduleConfirmTitle,
          titleSmall: true,
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppButton.primary(
                key: const Key('rescheduleConfirm'),
                label: l10n.rescheduleConfirmAction,
                onPressed: () => Navigator.of(context).pop(true),
              ),
              AppButton.ghost(
                label: l10n.rescheduleConfirmBack,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
          children: [
            SizedBox(height: ct.spacing.l),
            Text(
              _when(
                _event.startsAt,
                _event.endsAt,
                _event.roomNames.join(', '),
              ),
              style: ct.text.body.copyWith(
                color: ct.colors.muted,
                decoration: TextDecoration.lineThrough,
                decorationColor: ct.colors.muted,
              ),
            ),
            Text(
              _when(plan.startsAt, plan.endsAt, _roomName(plan.roomId, rooms)),
              key: const Key('rescheduleConfirmNew'),
              style: ct.text.rowTitle,
            ),
            SheetWarning(
              count == null
                  ? l10n.rescheduleConfirmNotify
                  : l10n.rescheduleConfirmParticipants(count),
            ),
          ],
        );
      },
    );
  }

  static String _when(DateTime start, DateTime end, String? room) => [
    '${DateFormat('EEE d.MM', 'pl').format(start)}, '
        '${_clock.format(start)}–${_clock.format(end)}',
    if (room != null && room.isNotEmpty) room,
  ].join(', ');

  Future<void> _pickDay() async {
    final day = await showDatePickerSheet(
      context,
      initial: _day.isBefore(_today) ? _today : _day,
      firstDate: _today,
      today: _today,
    );
    if (mounted && day != null) _changed(() => _day = day);
  }

  Future<void> _pickTime() async {
    final time = await showTimePickerSheet(
      context,
      initial: _time,
      duration: Duration(minutes: _minutes),
    );
    if (mounted && time != null) _changed(() => _time = time);
  }

  Future<void> _pickRoom(List<PlanningRoom> rooms) async {
    final l10n = AppLocalizations.of(context);
    final id = await showPickerSheet<String>(
      context,
      kicker: l10n.rescheduleTitle,
      title: l10n.rescheduleRoomTitle,
      options: [
        for (final room in rooms)
          PickerOption(
            value: room.id,
            title: room.name,
            subtitle: room.maxPeople == null
                ? null
                : l10n.addClassRoomWithLimit(room.name, room.maxPeople!),
          ),
      ],
      selected: _roomId,
    );
    if (mounted && id != null) _changed(() => _roomId = id);
  }

  String _message(Object error, AppLocalizations l10n) {
    if (error is PlanRejectedException) {
      switch (error.code) {
        case 'VERSION_CONFLICT':
          return l10n.rescheduleVersionConflict;
        case 'EVENT_NOT_EDITABLE':
          return l10n.rescheduleNotEditable;
      }
    }
    if (error is ApiException && error.statusCode == 404) {
      return l10n.rescheduleNotFound;
    }
    return planErrorMessage(error, l10n, saving: _saveError != null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final rooms = ref.watch(planningRoomsProvider);
    return EarlierLayouts.off(
      child: Scaffold(
        backgroundColor: ct.colors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubPageHeader(
              backLabel: _event.name ?? l10n.navSchedule,
              title: l10n.rescheduleTitle,
            ),
            Expanded(
              child: rooms.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => ClientErrorState(
                  text: l10n.addClassLoadError,
                  retryLabel: l10n.scheduleRetryButton,
                  onRetry: () => ref.invalidate(planningRoomsProvider),
                ),
                data: (rooms) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(
                          sp.page,
                          sp.s,
                          sp.page,
                          sp.l,
                        ),
                        children: [
                          Text(
                            l10n.rescheduleCurrent(
                              _when(
                                _event.startsAt,
                                _event.endsAt,
                                _event.roomNames.join(', '),
                              ),
                            ),
                            style: ct.text.meta,
                          ),
                          ..._fields(l10n, rooms),
                          ..._status(l10n),
                          SheetWarning(l10n.rescheduleInfo),
                          if (_saveError case final error?)
                            Padding(
                              padding: EdgeInsets.only(top: sp.m),
                              child: Text(
                                _message(error, l10n),
                                key: const Key('rescheduleSaveError'),
                                style: ct.text.meta.copyWith(
                                  color: ct.colors.orangeText,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          sp.page,
                          sp.m,
                          sp.page,
                          sp.section,
                        ),
                        child: AppButton.primary(
                          key: const Key('rescheduleSave'),
                          label: l10n.rescheduleSave,
                          loading: _saving,
                          onPressed: _canSave ? () => _save(rooms) : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _fields(AppLocalizations l10n, List<PlanningRoom> rooms) {
    final ct = context.ct;
    final p = ct.pickers;
    final end = DateTime(
      _day.year,
      _day.month,
      _day.day,
      _time.hour,
      _time.minute,
    ).add(Duration(minutes: _minutes));
    Widget label(String text) => Padding(
      padding: EdgeInsets.only(top: ct.spacing.l, bottom: ct.spacing.s),
      child: Text(text, style: ct.text.fieldLabelAbove),
    );
    final current = _event.endsAt.difference(_event.startsAt).inMinutes;
    return [
      label(l10n.addClassDay),
      PickerField(
        key: const Key('rescheduleDay'),
        title: DateFormat('EEEE, d MMMM y', 'pl').format(_day),
        onTap: _saving ? null : _pickDay,
      ),
      label(l10n.addClassStartTime),
      PickerField(
        key: const Key('rescheduleTime'),
        title: formatPickerTime(_time),
        subtitle: l10n.timePickerRange(
          formatPickerTime(_time),
          _clock.format(end),
        ),
        onTap: _saving ? null : _pickTime,
      ),
      label(l10n.durationLabel),
      DurationStepper(
        key: const Key('rescheduleDuration'),
        minutes: _minutes,
        min: math.min(p.durationMin, current),
        max: math.max(p.durationMax, current),
        onChanged: _saving ? null : (m) => _changed(() => _minutes = m),
      ),
      if (rooms.isNotEmpty) ...[
        label(l10n.addClassRoom),
        PickerField(
          key: const Key('rescheduleRoom'),
          title: _roomName(_roomId, rooms) ?? _event.roomNames.join(', '),
          onTap: _saving ? null : () => _pickRoom(rooms),
        ),
      ],
    ];
  }

  /// The result of checking the new time, or why it cannot be checked.
  List<Widget> _status(AppLocalizations l10n) {
    final ct = context.ct;
    final plan = _plan;
    final gap = SizedBox(height: ct.spacing.section);
    if (_unchanged(plan)) {
      return [gap, Text(l10n.rescheduleUnchanged, style: ct.text.meta)];
    }
    if (_saveError != null && _preview == null && !_loading) return const [];
    if (_loading) {
      return [
        gap,
        Row(
          children: [
            SizedBox.square(
              dimension: ct.sizes.icon,
              child: const CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: ct.spacing.m),
            Expanded(
              child: Text(l10n.addClassPreviewLoading, style: ct.text.meta),
            ),
          ],
        ),
      ];
    }
    if (_error case final error?) {
      return [
        gap,
        Text(
          _message(error, l10n),
          style: ct.text.meta.copyWith(color: ct.colors.orangeText),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton.ghost(
            label: l10n.scheduleRetryButton,
            onPressed: () => _changed(() {}),
          ),
        ),
      ];
    }
    final preview = _preview;
    if (preview == null) return const [];
    final issues = [
      ...preview.warnings,
      for (final occurrence in preview.occurrences) ...occurrence.issues,
    ];
    final blocked =
        preview.occurrences.isEmpty ||
        preview.conflictCount > 0 ||
        preview.occurrences.any((o) => o.excluded || o.hasBlockingIssue);
    return [
      if (blocked)
        ChangeStrip(
          key: const Key('rescheduleConflict'),
          preview.occurrences.isEmpty
              ? l10n.addClassErrorNoOccurrences
              : l10n.addClassConflicts,
        )
      else ...[
        gap,
        Text(
          l10n.addClassNoConflicts,
          key: const Key('rescheduleFree'),
          style: ct.text.rowTitle,
        ),
      ],
      if (issues.isNotEmpty)
        ConsequenceList(
          items: [
            for (final issue in issues)
              Consequence(
                icon: issue.blocking
                    ? Icons.block
                    : Icons.warning_amber_rounded,
                title: describePlanIssue(issue, l10n),
              ),
          ],
        ),
    ];
  }
}
