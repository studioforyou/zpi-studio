import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/schedule/data/class_planning_api.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/presentation/plan_messages.dart';
import 'package:mobile/features/schedule/presentation/widgets/plan_form.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// How long the form waits after a change before it checks the plan.
const previewDelay = Duration(milliseconds: 400);

/// Whether the class happens once or repeats every week.
enum ClassRepeat { once, weekly }

/// Lets the trainer add a one-off or recurring group class run by
/// themselves, showing conflicts with other classes, rooms and leave before
/// saving (#281). Saving returns the [AddedItem] of its first date.
class AddClassScreen extends ConsumerStatefulWidget {
  const AddClassScreen({super.key, this.initialDay, this.today});

  /// The day the form starts with; tomorrow when `null`.
  final DateTime? initialDay;

  /// The first day a class can take place on; the device's date by default.
  final DateTime? today;

  @override
  ConsumerState<AddClassScreen> createState() => _AddClassScreenState();
}

class _AddClassScreenState extends ConsumerState<AddClassScreen> {
  final _capacityController = TextEditingController();

  ClassRepeat _repeat = ClassRepeat.once;
  PlanningServiceType? _serviceType;
  PlanningRoom? _room;
  late DateTime _day;
  Set<int> _weekdays = {};
  late DateTime _endsOn;
  Set<DateTime> _excludedDates = {};
  TimeOfDay _startTime = const TimeOfDay(hour: 18, minute: 0);
  int _minutes = 60;

  Timer? _previewTimer;

  /// Counts preview requests, so that only the latest one is shown.
  int _previewRequest = 0;
  bool _previewLoading = false;
  PlanPreview? _preview;
  Object? _previewError;

  bool _saving = false;
  Object? _saveError;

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
    _weekdays = {_day.weekday};
    _endsOn = DateTime(_day.year, _day.month + 1, _day.day);
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    _capacityController.dispose();
    super.dispose();
  }

  /// `null` when the field is empty, so the service type's limit applies.
  int? get _capacity => int.tryParse(_capacityController.text.trim());

  bool get _capacityValid {
    final text = _capacityController.text.trim();
    return text.isEmpty || (_capacity != null && _capacity! >= 1);
  }

  /// The plan the form describes, or `null` while it is incomplete.
  ClassPlan? get _plan {
    final serviceType = _serviceType;
    final room = _room;
    if (serviceType == null || room == null || !_capacityValid) return null;
    switch (_repeat) {
      case ClassRepeat.once:
        final startsAt = DateTime(
          _day.year,
          _day.month,
          _day.day,
          _startTime.hour,
          _startTime.minute,
        );
        return OneOffClassPlan(
          serviceTypeId: serviceType.id,
          roomId: room.id,
          capacity: _capacity,
          startsAt: startsAt,
          endsAt: startsAt.add(Duration(minutes: _minutes)),
        );
      case ClassRepeat.weekly:
        if (_weekdays.isEmpty) return null;
        return RecurringClassPlan(
          serviceTypeId: serviceType.id,
          roomId: room.id,
          capacity: _capacity,
          weekdays: _weekdays,
          startTime: _startTime,
          durationMinutes: _minutes,
          startsOn: _day,
          endsOn: _endsOn,
          excludedDates: _excludedDates,
        );
    }
  }

  /// Applies a change of the form and checks the new plan after a pause.
  void _changed(VoidCallback change, {bool keepExcludedDates = false}) {
    setState(() {
      change();
      if (!keepExcludedDates) _excludedDates = {};
      _saveError = null;
      _preview = null;
      _previewError = null;
    });
    _schedulePreview();
  }

  void _schedulePreview() {
    _previewTimer?.cancel();
    // Answers to earlier plans are not shown any more.
    _previewRequest++;
    final plan = _plan;
    if (plan == null) {
      setState(() => _previewLoading = false);
      return;
    }
    setState(() => _previewLoading = true);
    _previewTimer = Timer(previewDelay, () => _runPreview(plan));
  }

  Future<void> _runPreview(ClassPlan plan) async {
    final request = ++_previewRequest;
    try {
      final preview = await ref.read(classPlanningApiProvider).preview(plan);
      if (mounted && request == _previewRequest) {
        setState(() {
          _preview = preview;
          _previewError = null;
          _previewLoading = false;
        });
      }
    } catch (e) {
      if (mounted && request == _previewRequest) {
        setState(() {
          _preview = null;
          _previewError = e;
          _previewLoading = false;
        });
      }
    }
  }

  void _toggleExcluded(DateTime date) {
    _changed(() {
      final excluded = {..._excludedDates};
      if (!excluded.remove(date)) excluded.add(date);
      _excludedDates = excluded;
    }, keepExcludedDates: true);
  }

  bool get _canSave =>
      !_saving &&
      !_previewLoading &&
      _plan != null &&
      _preview != null &&
      _preview!.conflictCount == 0 &&
      _preview!.occurrences.any((occurrence) => !occurrence.excluded);

  Future<void> _save() async {
    final plan = _plan;
    final preview = _preview;
    if (!_canSave || plan == null || preview == null) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await ref.read(classPlanningApiProvider).create(plan);
      ref.invalidate(ownScheduleProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).addClassSaved)),
      );
      final first = preview.occurrences.firstWhere((o) => !o.excluded).date;
      context.pop<AddedItem>((day: first, eventId: null));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saveError = e);
      // Someone may have taken the time meanwhile: show the current conflicts.
      if (e is ApiException && e.statusCode == 409) _schedulePreview();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final serviceTypes = ref.watch(planningServiceTypesProvider);
    final rooms = ref.watch(planningRoomsProvider);
    final preview = _preview;
    final loaded = switch ((serviceTypes, rooms)) {
      (AsyncData(value: final types), AsyncData(value: final rooms)) => (
        types,
        rooms,
      ),
      _ => null,
    };
    return PlanFormPage(
      title: l10n.addClassTitle,
      button: loaded == null
          ? null
          : AppButton.primary(
              key: const Key('addClassSave'),
              label: _repeat == ClassRepeat.weekly && preview != null
                  ? l10n.addClassSaveSeries(
                      preview.occurrences.where((o) => !o.excluded).length,
                    )
                  : l10n.addClassSave,
              loading: _saving,
              onPressed: _canSave ? _save : null,
            ),
      body: switch ((serviceTypes, rooms)) {
        _ when loaded != null => _form(loaded.$1, loaded.$2, l10n),
        (AsyncError(), _) || (_, AsyncError()) => ClientErrorState(
          text: l10n.addClassLoadError,
          retryLabel: l10n.scheduleRetryButton,
          onRetry: () {
            ref.invalidate(planningServiceTypesProvider);
            ref.invalidate(planningRoomsProvider);
          },
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _form(
    List<PlanningServiceType> serviceTypes,
    List<PlanningRoom> rooms,
    AppLocalizations l10n,
  ) {
    final ct = context.ct;
    final p = ct.pickers;
    final weekly = _repeat == ClassRepeat.weekly;
    final serviceType = _serviceType;
    final room = _room;
    return PlanFormFields(
      children: [
        PlanFormLabel(l10n.addClassServiceType),
        if (serviceTypes.isEmpty)
          Text(l10n.addClassNoServiceTypes, style: ct.text.meta)
        else
          PickerField(
            key: const Key('addClassServiceType'),
            title: serviceType?.name ?? l10n.addClassServiceType,
            subtitle: serviceType == null
                ? null
                : l10n.durationMinutes(serviceType.defaultDurationMinutes),
            onTap: _saving ? null : () => _pickServiceType(serviceTypes),
          ),
        PlanFormLabel(l10n.addClassRepeat),
        AppSegmented<ClassRepeat>(
          key: const Key('addClassRepeat'),
          segments: [
            AppSegment(ClassRepeat.once, l10n.addClassOnce),
            AppSegment(ClassRepeat.weekly, l10n.addClassWeekly),
          ],
          selected: _repeat,
          onChanged: (repeat) {
            if (!_saving && repeat != _repeat) {
              _changed(() => _repeat = repeat);
            }
          },
        ),
        if (weekly) ...[
          PlanFormLabel(l10n.addClassWeekdays),
          _WeekdayToggles(
            selected: _weekdays,
            onChanged: _saving
                ? null
                : (weekdays) => _changed(() => _weekdays = weekdays),
          ),
          if (_weekdays.isEmpty) PlanFormError(l10n.addClassWeekdaysRequired),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PlanFormLabel(l10n.addClassStartsOn),
                    PickerField(
                      key: const Key('addClassDay'),
                      title: planFormShortDay(_day),
                      onTap: _saving ? null : () => _pickDay(start: true),
                    ),
                  ],
                ),
              ),
              SizedBox(width: ct.spacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PlanFormLabel(l10n.addClassEndsOn),
                    PickerField(
                      key: const Key('addClassEndsOn'),
                      title: planFormShortDay(_endsOn),
                      onTap: _saving ? null : () => _pickDay(start: false),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ] else ...[
          PlanFormLabel(l10n.addClassDay),
          PickerField(
            key: const Key('addClassDay'),
            title: planFormDay(_day),
            onTap: _saving ? null : () => _pickDay(start: true),
          ),
        ],
        PlanFormLabel(l10n.planFormStart),
        PlanTimeField(
          key: const Key('addClassStartTime'),
          time: _startTime,
          minutes: _minutes,
          onChanged: _saving
              ? null
              : (time) {
                  if (mounted) _changed(() => _startTime = time);
                },
        ),
        PlanFormLabel(l10n.durationLabel),
        DurationStepper(
          key: const Key('addClassDuration'),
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
            key: const Key('addClassRoom'),
            title: room?.name ?? l10n.addClassRoom,
            subtitle: room?.maxPeople == null
                ? null
                : l10n.addClassRoomLimit(room!.maxPeople!),
            onTap: _saving ? null : () => _pickRoom(rooms),
          ),
        PlanFormLabel(l10n.addClassCapacity),
        TextField(
          key: const Key('addClassCapacity'),
          controller: _capacityController,
          enabled: !_saving,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            hintText: serviceType?.maxParticipants?.toString(),
            helperText: serviceType?.maxParticipants == null
                ? l10n.addClassCapacityHint
                : l10n.addClassCapacityDefault(serviceType!.maxParticipants!),
            errorText: _capacityValid ? null : l10n.addClassCapacityInvalid,
          ),
          onChanged: (_) => _changed(() {}),
        ),
        ..._status(l10n, weekly),
        if (_saveError case final error?)
          PlanFormError(planErrorMessage(error, l10n, saving: true)),
      ],
    );
  }

  /// The result of checking the plan, or why it cannot be checked yet.
  List<Widget> _status(AppLocalizations l10n, bool weekly) {
    final ct = context.ct;
    if (_plan == null) {
      return [
        SizedBox(height: ct.spacing.section),
        Text(l10n.addClassPreviewIncomplete, style: ct.text.meta),
      ];
    }
    if (_previewLoading) return const [PlanCheckLoading()];
    if (_previewError case final error?) {
      return [
        PlanCheckError(
          text: planErrorMessage(error, l10n),
          onRetry: _schedulePreview,
        ),
      ];
    }
    final preview = _preview;
    if (preview == null) return const [];
    return [
      PlanCheckResult(
        preview: preview,
        recurring: weekly,
        onToggleExcluded: _saving ? null : _toggleExcluded,
      ),
    ];
  }

  Future<void> _pickServiceType(List<PlanningServiceType> types) async {
    final l10n = AppLocalizations.of(context);
    final picked = await showPickerSheet<PlanningServiceType>(
      context,
      kicker: l10n.addClassTitle,
      title: l10n.addClassServiceType,
      options: [
        for (final type in types)
          PickerOption(
            value: type,
            title: type.name,
            subtitle: l10n.durationMinutes(type.defaultDurationMinutes),
          ),
      ],
      selected: _serviceType,
    );
    if (!mounted || picked == null) return;
    _changed(() {
      _serviceType = picked;
      _minutes = picked.defaultDurationMinutes;
    });
  }

  Future<void> _pickRoom(List<PlanningRoom> rooms) async {
    final l10n = AppLocalizations.of(context);
    final picked = await showPickerSheet<PlanningRoom>(
      context,
      kicker: l10n.addClassTitle,
      title: l10n.addClassRoom,
      options: [
        for (final room in rooms)
          PickerOption(
            value: room,
            title: room.name,
            subtitle: room.maxPeople == null
                ? null
                : l10n.addClassRoomLimit(room.maxPeople!),
          ),
      ],
      selected: _room,
    );
    if (mounted && picked != null) _changed(() => _room = picked);
  }

  Future<void> _pickDay({required bool start}) async {
    final picked = await pickPlanDay(
      context,
      current: start ? _day : _endsOn,
      firstDate: start ? _today : _day,
      lastDate: DateTime(_today.year + 1, _today.month, _today.day),
      today: _today,
    );
    if (!mounted || picked == null) return;
    _changed(() {
      if (start) {
        _day = picked;
        if (_repeat == ClassRepeat.once) _weekdays = {picked.weekday};
        if (!_endsOn.isAfter(picked)) {
          _endsOn = DateTime(picked.year, picked.month + 1, picked.day);
        }
      } else {
        _endsOn = picked;
      }
    });
  }
}

/// Seven toggles in a hairline frame for the weekdays of a recurring class.
/// A chosen day has an ink outline and the selected weight.
class _WeekdayToggles extends StatelessWidget {
  const _WeekdayToggles({required this.selected, required this.onChanged});

  final Set<int> selected;

  /// `null` disables the toggles.
  final ValueChanged<Set<int>>? onChanged;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final changed = onChanged;
    final names = AppLocalizations.of(context).calendarWeekdaysShort.split(',');
    return Container(
      height: ct.sizes.segmentHeight,
      decoration: BoxDecoration(border: Border.fromBorderSide(ct.hairline)),
      child: Row(
        children: [
          for (var weekday = 1; weekday <= 7; weekday++)
            Expanded(
              child: Semantics(
                selected: selected.contains(weekday),
                button: true,
                child: InkWell(
                  key: Key('addClassWeekday$weekday'),
                  onTap: changed == null
                      ? null
                      : () => changed(
                          selected.contains(weekday)
                              ? ({...selected}..remove(weekday))
                              : {...selected, weekday},
                        ),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: selected.contains(weekday)
                        ? BoxDecoration(
                            border: Border.all(
                              color: c.ink,
                              width: ct.shape.focusOutline,
                            ),
                          )
                        : null,
                    child: Text(
                      names[weekday - 1],
                      maxLines: 1,
                      style: selected.contains(weekday)
                          ? ct.text.segment.copyWith(
                              fontWeight: ct.text.selectedWeight,
                            )
                          : ct.text.segment.copyWith(color: c.muted),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
