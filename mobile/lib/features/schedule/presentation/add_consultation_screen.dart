import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/schedule/data/class_planning_api.dart';
import 'package:mobile/features/schedule/data/consultation_api.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/presentation/plan_messages.dart';
import 'package:mobile/features/schedule/presentation/widgets/plan_form.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Reserves the trainer and a whole room without creating a client account
/// (#281). Saving returns the [AddedItem] of the new consultation.
class AddConsultationScreen extends ConsumerStatefulWidget {
  const AddConsultationScreen({super.key, this.initialDay, this.today});

  /// The day the form starts with; tomorrow when `null`.
  final DateTime? initialDay;

  /// The first day a consultation can take place on; the device's date by
  /// default.
  final DateTime? today;

  @override
  ConsumerState<AddConsultationScreen> createState() =>
      _AddConsultationScreenState();
}

class _AddConsultationScreenState extends ConsumerState<AddConsultationScreen> {
  final _guest = TextEditingController();
  late final TrainerOverviewScope? _scope;
  late DateTime _day;
  TimeOfDay _time = const TimeOfDay(hour: 18, minute: 0);
  int _minutes = 60;
  String? _roomId;
  Timer? _timer;
  int _revision = 0;
  bool _loading = false;
  bool _saving = false;
  PlanPreview? _preview;
  Object? _error;
  Object? _saveError;

  bool get _active =>
      mounted &&
      _scope != null &&
      trainerOverviewScope(ref.read(authControllerProvider)) == _scope;

  DateTime get _today {
    final today = widget.today ?? DateTime.now();
    return DateTime(today.year, today.month, today.day);
  }

  @override
  void initState() {
    super.initState();
    final initial =
        widget.initialDay ??
        DateTime(_today.year, _today.month, _today.day + 1);
    _day = DateTime(initial.year, initial.month, initial.day);
    _scope = trainerOverviewScope(ref.read(authControllerProvider));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _guest.dispose();
    super.dispose();
  }

  ConsultationPlan? get _plan {
    final room = _roomId;
    if (room == null) return null;
    final start = DateTime(
      _day.year,
      _day.month,
      _day.day,
      _time.hour,
      _time.minute,
    );
    return ConsultationPlan(
      roomId: room,
      startsAt: start,
      endsAt: start.add(Duration(minutes: _minutes)),
      guestName: _guest.text,
    );
  }

  void _changed(VoidCallback change) {
    _timer?.cancel();
    // Invalidate in-flight responses immediately, including during the debounce.
    final revision = ++_revision;
    setState(() {
      change();
      _preview = null;
      _error = null;
      _saveError = null;
      _loading = _plan != null;
    });
    final plan = _plan;
    if (plan != null) {
      _timer = Timer(
        const Duration(milliseconds: 400),
        () => _check(plan, revision),
      );
    }
  }

  Future<void> _check(ConsultationPlan plan, int revision) async {
    try {
      final preview = await ref.read(consultationApiProvider).preview(plan);
      if (!_active || revision != _revision) return;
      setState(() {
        _preview = preview;
        _loading = false;
      });
    } catch (e) {
      if (!_active || revision != _revision) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  bool get _canSave =>
      !_saving &&
      !_loading &&
      _active &&
      _plan != null &&
      _preview != null &&
      _preview!.conflictCount == 0 &&
      _preview!.occurrences.isNotEmpty &&
      !_preview!.occurrences.any((o) => o.excluded || o.hasBlockingIssue);

  Future<void> _save() async {
    final plan = _plan;
    if (!_canSave || plan == null) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final event = await ref.read(consultationApiProvider).create(plan);
      if (!mounted || !_active) return;
      ref.invalidate(ownScheduleProvider);
      final start = event.startsAt;
      context.pop<AddedItem>((
        day: DateTime(start.year, start.month, start.day),
        eventId: event.id,
      ));
    } catch (e) {
      if (!_active) return;
      // A free preview does not reserve the slot; recheck after a concurrent
      // booking.
      setState(() {
        _saving = false;
        _saveError = e;
        _preview = null;
        _loading = true;
      });
      await _check(plan, ++_revision);
    }
  }

  Future<void> _pickDay() async {
    final day = await pickPlanDay(
      context,
      current: _day,
      firstDate: _today,
      lastDate: DateTime(_today.year + 2, _today.month, _today.day),
      today: _today,
    );
    if (_active && day != null) _changed(() => _day = day);
  }

  Future<void> _pickRoom(List<PlanningRoom> rooms) async {
    final l10n = AppLocalizations.of(context);
    final id = await showPickerSheet<String>(
      context,
      kicker: l10n.consultationTitle,
      title: l10n.addClassRoom,
      options: [
        for (final room in rooms)
          PickerOption(value: room.id, title: room.name),
      ],
      selected: _roomId,
    );
    if (_active && id != null) _changed(() => _roomId = id);
  }

  String _message(Object error, AppLocalizations l10n) {
    if (error is PlanRejectedException &&
        error.code == 'VALIDATION_FAILED' &&
        error.field == 'startsAt') {
      return l10n.consultationPast;
    }
    if (_saveError != null &&
        error is ApiException &&
        error.statusCode != null &&
        error.statusCode! >= 500) {
      return l10n.consultationSaveError;
    }
    return planErrorMessage(error, l10n, saving: _saveError != null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scope = trainerOverviewScope(ref.watch(authControllerProvider));
    final rooms = ref.watch(planningRoomsProvider);
    final active = scope != null && scope == _scope;
    final loaded = active ? rooms.value : null;
    return PlanFormPage(
      title: l10n.consultationTitle,
      button: loaded == null
          ? null
          : AppButton.primary(
              key: const Key('consultationSave'),
              label: l10n.consultationSave,
              loading: _saving,
              onPressed: _canSave && loaded.any((r) => r.id == _roomId)
                  ? _save
                  : null,
            ),
      body: !active
          ? const SizedBox()
          : rooms.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => ClientErrorState(
                text: l10n.addClassLoadError,
                retryLabel: l10n.scheduleRetryButton,
                onRetry: () => ref.invalidate(planningRoomsProvider),
              ),
              data: (rooms) => _form(rooms, l10n),
            ),
    );
  }

  Widget _form(List<PlanningRoom> rooms, AppLocalizations l10n) {
    final ct = context.ct;
    final p = ct.pickers;
    final room = rooms.where((r) => r.id == _roomId).firstOrNull;
    return PlanFormFields(
      children: [
        PlanFormLabel(l10n.addClassDay),
        PickerField(
          key: const Key('consultationDay'),
          title: planFormDay(_day),
          onTap: _saving ? null : _pickDay,
        ),
        PlanFormLabel(l10n.planFormStart),
        PlanTimeField(
          key: const Key('consultationTime'),
          time: _time,
          minutes: _minutes,
          onChanged: _saving
              ? null
              : (time) {
                  if (_active) _changed(() => _time = time);
                },
        ),
        PlanFormLabel(l10n.durationLabel),
        DurationStepper(
          key: const Key('consultationDuration'),
          minutes: _minutes,
          min: math.min(p.durationMin, _minutes),
          max: math.max(p.durationMax, _minutes),
          onChanged: _saving ? null : (m) => _changed(() => _minutes = m),
        ),
        PlanFormLabel(l10n.addClassRoom),
        if (rooms.isEmpty)
          Text(l10n.addClassNoRooms, style: ct.text.meta)
        else
          PickerField(
            key: const Key('consultationRoom'),
            title: room?.name ?? l10n.addClassRoom,
            onTap: _saving ? null : () => _pickRoom(rooms),
          ),
        PlanFormLabel(l10n.consultationGuest),
        TextField(
          key: const Key('consultationGuest'),
          controller: _guest,
          enabled: !_saving,
          maxLength: 120,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: l10n.consultationGuestHint,
            counterText: '',
          ),
        ),
        PlanFormHint(l10n.consultationInfo),
        ..._status(l10n),
        if (_saveError case final error?) PlanFormError(_message(error, l10n)),
      ],
    );
  }

  List<Widget> _status(AppLocalizations l10n) {
    final ct = context.ct;
    if (_plan == null) {
      return [
        SizedBox(height: ct.spacing.section),
        Text(l10n.consultationIncomplete, style: ct.text.meta),
      ];
    }
    if (_loading) return const [PlanCheckLoading()];
    if (_error case final error?) {
      return [
        PlanCheckError(
          text: _message(error, l10n),
          onRetry: () => _changed(() {}),
        ),
      ];
    }
    final preview = _preview;
    if (preview == null) return const [];
    return [PlanCheckResult(preview: preview)];
  }
}
