import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/features/schedule/data/class_planning_api.dart';
import 'package:mobile/features/schedule/data/personal_training_planning_api.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/presentation/plan_messages.dart';
import 'package:mobile/features/schedule/presentation/widgets/plan_form.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_pass_line.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Plans a personal training with a trainee on one of their passes (#281).
/// Saving returns the [AddedItem] of the new training.
class AddPersonalTrainingScreen extends ConsumerStatefulWidget {
  const AddPersonalTrainingScreen({
    super.key,
    this.initialDay,
    this.today,
    this.customer,
  });

  /// The day the form starts with; tomorrow when `null`.
  final DateTime? initialDay;

  /// The first day a training can take place on; the device's date by
  /// default.
  final DateTime? today;

  /// The trainee the form starts with, when it is opened from their
  /// overview ("Zaplanuj trening").
  final CustomerSummary? customer;

  @override
  ConsumerState<AddPersonalTrainingScreen> createState() =>
      _AddPersonalTrainingScreenState();
}

class _AddPersonalTrainingScreenState
    extends ConsumerState<AddPersonalTrainingScreen> {
  late final TrainerOverviewScope? _scope;
  late DateTime _day;
  TimeOfDay _time = const TimeOfDay(hour: 18, minute: 0);
  int _minutes = 60;
  CustomerSummary? _customer;
  String? _serviceId;
  String? _roomId;
  String? _passId;
  Timer? _timer;
  int _revision = 0;
  bool _loading = false;
  bool _saving = false;
  PersonalTrainingPreview? _preview;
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
    _customer = widget.customer;
    _scope = trainerOverviewScope(ref.read(authControllerProvider));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  PersonalTrainingPlan? get _plan {
    if (_customer == null || _serviceId == null || _roomId == null) {
      return null;
    }
    final start = DateTime(
      _day.year,
      _day.month,
      _day.day,
      _time.hour,
      _time.minute,
    );
    return PersonalTrainingPlan(
      customerId: _customer!.id,
      serviceTypeId: _serviceId!,
      roomId: _roomId!,
      startsAt: start,
      endsAt: start.add(Duration(minutes: _minutes)),
    );
  }

  void _changed(VoidCallback update) {
    _timer?.cancel();
    final revision = ++_revision;
    setState(() {
      update();
      _preview = null;
      _error = null;
      _saveError = null;
      _loading = _plan != null;
    });
    final plan = _plan;
    if (plan != null) {
      _timer = Timer(
        const Duration(milliseconds: 350),
        () => _check(plan, revision),
      );
    }
  }

  Future<void> _check(PersonalTrainingPlan plan, int revision) async {
    try {
      final preview = await ref
          .read(personalTrainingPlanningApiProvider)
          .preview(plan);
      if (!_active || revision != _revision) return;
      setState(() {
        _preview = preview;
        _loading = false;
        if (!preview.passes.any((p) => p.id == _passId)) {
          _passId = preview.passes.length == 1
              ? preview.passes.single.id
              : null;
        }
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
      _active &&
      !_saving &&
      !_loading &&
      (_preview?.allowed ?? false) &&
      _plan != null &&
      (_preview?.passes.any((p) => p.id == _passId) ?? false);

  Future<void> _save() async {
    if (!_canSave) return;
    final plan = _plan!;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final id = await ref
          .read(personalTrainingPlanningApiProvider)
          .create(plan, _passId!);
      if (!mounted || !_active) return;
      ref.invalidate(ownScheduleProvider);
      ref.invalidate(ownPersonalTrainingsProvider);
      ref.invalidate(ownTraineesProvider);
      ref.invalidate(traineeOverviewsProvider);
      ref.invalidate(traineeOverviewProvider);
      ref.invalidate(traineeCalendarProvider);
      context.pop<AddedItem>((day: _day, eventId: id));
    } catch (e) {
      if (!_active) return;
      setState(() {
        _saving = false;
        _saveError = e;
        _loading = true;
        _preview = null;
      });
      await _check(plan, ++_revision);
    }
  }

  Future<void> _pickCustomer() async {
    final customer = await showAppSheet<CustomerSummary>(
      context,
      builder: (_) => EarlierLayouts.off(child: _CustomerSheet(scope: _scope!)),
    );
    if (_active && customer != null) {
      _changed(() {
        _customer = customer;
        _passId = null;
      });
    }
  }

  Future<void> _pickService(List<PlanningServiceType> services) async {
    final l10n = AppLocalizations.of(context);
    final picked = await showPickerSheet<String>(
      context,
      kicker: l10n.personalPlanTitle,
      title: l10n.personalPlanService,
      options: [
        for (final service in services)
          PickerOption(
            value: service.id,
            title: service.name,
            subtitle: l10n.durationMinutes(service.defaultDurationMinutes),
          ),
      ],
      selected: _serviceId,
    );
    if (!_active || picked == null) return;
    _changed(() {
      _serviceId = picked;
      _minutes = services
          .firstWhere((s) => s.id == picked)
          .defaultDurationMinutes;
    });
  }

  Future<void> _pickRoom(List<PlanningRoom> rooms) async {
    final l10n = AppLocalizations.of(context);
    final picked = await showPickerSheet<String>(
      context,
      kicker: l10n.personalPlanTitle,
      title: l10n.addClassRoom,
      options: [
        for (final room in rooms)
          PickerOption(value: room.id, title: room.name),
      ],
      selected: _roomId,
    );
    if (_active && picked != null) _changed(() => _roomId = picked);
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

  void _showPaymentInfo() {
    final l10n = AppLocalizations.of(context);
    showAppSheet<void>(
      context,
      builder: (context) => EarlierLayouts.off(
        child: AppSheet(
          title: l10n.personalPlanPaymentInfoTitle,
          titleSmall: true,
          children: [SheetHint(l10n.personalPlanPaymentInfo)],
        ),
      ),
    );
  }

  /// The reasons that mean the trainee has no pass for this training.
  static const _passReasons = {
    'NO_ELIGIBLE_PASS',
    'PASS_NOT_USABLE',
    'PASS_ENTRIES_EXHAUSTED',
    'PASS_SERVICE_MISMATCH',
  };

  String _reason(String? code, AppLocalizations l10n) => switch (code) {
    'CUSTOMER_SCHEDULE_CONFLICT' => l10n.personalPlanCustomerBusy,
    'CUSTOMER_NOT_ACTIVE' => l10n.personalPlanCustomerInactive,
    'REQUIRED_DOCUMENTS_MISSING' => l10n.personalPlanDocuments,
    'AGE_RESTRICTION' => l10n.personalPlanAge,
    'NO_ELIGIBLE_PASS' ||
    'PASS_NOT_USABLE' ||
    'PASS_ENTRIES_EXHAUSTED' ||
    'PASS_SERVICE_MISMATCH' => l10n.personalPlanNoPass,
    _ => l10n.addClassErrorInvalid,
  };

  String _errorMessage(Object error, AppLocalizations l10n) {
    if (error is PlanRejectedException &&
        const {
          'CUSTOMER_SCHEDULE_CONFLICT',
          'CUSTOMER_NOT_ACTIVE',
          'REQUIRED_DOCUMENTS_MISSING',
          'AGE_RESTRICTION',
          'NO_ELIGIBLE_PASS',
          'PASS_NOT_USABLE',
          'PASS_ENTRIES_EXHAUSTED',
          'PASS_SERVICE_MISMATCH',
        }.contains(error.code)) {
      return _reason(error.code, l10n);
    }
    return planErrorMessage(error, l10n);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scope = trainerOverviewScope(ref.watch(authControllerProvider));
    if (!_active || scope != _scope) return const SizedBox();
    return PlanFormPage(
      title: l10n.personalPlanTitle,
      button: AppButton.primary(
        key: const Key('personalPlanSave'),
        label: l10n.personalPlanSave,
        loading: _saving,
        onPressed: _canSave ? _save : null,
      ),
      body: AbsorbPointer(
        absorbing: _saving,
        child: PlanFormFields(children: _fields(l10n)),
      ),
    );
  }

  List<Widget> _fields(AppLocalizations l10n) {
    final ct = context.ct;
    final p = ct.pickers;
    final services = ref.watch(personalPlanningServicesProvider);
    final rooms = ref.watch(planningRoomsProvider);
    final customer = _customer;
    return [
      PlanFormLabel(l10n.personalPlanCustomer),
      PersonPickerField(
        key: const Key('personalPlanCustomer'),
        name: customer?.displayName ?? l10n.personalPlanChooseCustomer,
        note: customer == null
            ? null
            : customer.isChild
            ? l10n.personalPlanChild
            : l10n.personalPlanAdult,
        onTap: _pickCustomer,
      ),
      PlanFormLabel(l10n.personalPlanService),
      ...services.when(
        loading: () => const [LinearProgressIndicator()],
        error: (e, _) => [
          PlanCheckError(
            text: _errorMessage(e, l10n),
            onRetry: () => ref.invalidate(personalPlanningServicesProvider),
          ),
        ],
        data: (items) => [
          if (items.isEmpty)
            Text(l10n.personalPlanNoServices, style: ct.text.meta)
          else
            PickerField(
              key: const Key('personalPlanService'),
              title:
                  items.where((s) => s.id == _serviceId).firstOrNull?.name ??
                  l10n.personalPlanService,
              onTap: () => _pickService(items),
            ),
        ],
      ),
      PlanFormLabel(l10n.addClassDay),
      PickerField(
        key: const Key('personalPlanDay'),
        title: planFormDay(_day),
        onTap: _pickDay,
      ),
      PlanFormLabel(l10n.planFormStart),
      PlanTimeField(
        key: const Key('personalPlanTime'),
        time: _time,
        minutes: _minutes,
        onChanged: (time) {
          if (_active) _changed(() => _time = time);
        },
      ),
      PlanFormLabel(l10n.durationLabel),
      DurationStepper(
        key: const Key('personalPlanDuration'),
        minutes: _minutes,
        min: math.min(p.durationMin, _minutes),
        max: math.max(p.durationMax, _minutes),
        onChanged: (m) => _changed(() => _minutes = m),
      ),
      PlanFormLabel(l10n.addClassRoom),
      ...rooms.when(
        loading: () => const [LinearProgressIndicator()],
        error: (e, _) => [
          PlanCheckError(
            text: _errorMessage(e, l10n),
            onRetry: () => ref.invalidate(planningRoomsProvider),
          ),
        ],
        data: (items) => [
          if (items.isEmpty)
            Text(l10n.addClassNoRooms, style: ct.text.meta)
          else
            PickerField(
              key: const Key('personalPlanRoom'),
              title:
                  items.where((r) => r.id == _roomId).firstOrNull?.name ??
                  l10n.addClassRoom,
              onTap: () => _pickRoom(items),
            ),
        ],
      ),
      ..._status(l10n),
      if (_saveError case final error?) ...[
        PlanFormError(_errorMessage(error, l10n)),
        Text(l10n.personalPlanVerifySave, style: ct.text.meta),
      ],
    ];
  }

  /// The result of checking the training and the pass it uses.
  List<Widget> _status(AppLocalizations l10n) {
    final ct = context.ct;
    if (_loading) return const [PlanCheckLoading()];
    if (_error case final error?) {
      return [
        PlanCheckError(
          text: _errorMessage(error, l10n),
          onRetry: () => _changed(() {}),
        ),
      ];
    }
    final preview = _preview;
    if (preview == null) return const [];
    return [
      if (preview.allowed)
        PlanCheckFree(l10n.personalPlanAvailable)
      else
        ChangeStrip(
          key: const Key('planConflict'),
          switch (preview.participantReason) {
            null => l10n.addClassConflicts,
            final reason when _passReasons.contains(reason) =>
              l10n.personalPlanNoPassFor(
                (_customer?.displayName ?? '').split(' ').first,
              ),
            final reason => _reason(reason, l10n),
          },
        ),
      if (preview.issues.isNotEmpty)
        ConsequenceList(
          items: [
            for (final issue in preview.issues)
              planIssueConsequence(issue, l10n),
          ],
        ),
      if (preview.startsCooperation) SheetHint(l10n.personalPlanNewCooperation),
      if (preview.passes.isNotEmpty) ...[
        Padding(
          padding: EdgeInsets.only(top: ct.spacing.l),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.personalPlanPayment,
                  style: ct.text.fieldLabelAbove,
                ),
              ),
              IconButton(
                key: const Key('personalPlanPaymentInfo'),
                tooltip: l10n.personalPlanPaymentInfoTitle,
                icon: Icon(
                  Icons.info_outline,
                  size: ct.sizes.icon,
                  color: ct.colors.muted,
                ),
                onPressed: _showPaymentInfo,
              ),
            ],
          ),
        ),
        ChoiceOptions<String>(
          key: const Key('personalPlanPasses'),
          options: [
            for (final pass in preview.passes)
              ChoiceOption(
                value: pass.id,
                title: pass.name,
                subtitle: [
                  l10n.personalPlanPassValidity(
                    DateFormat('d.MM.y').format(pass.validUntil),
                  ),
                  pass.entriesRemaining == null
                      ? '∞'
                      : '${pass.entriesRemaining} → '
                            '${pass.entriesRemaining! - 1}',
                ].join(' · '),
              ),
          ],
          selected: _passId,
          onChanged: (id) => setState(() => _passId = id),
        ),
      ],
    ];
  }
}

/// "Wybierz podopiecznego": a search over the studio's customers.
class _CustomerSheet extends ConsumerStatefulWidget {
  const _CustomerSheet({required this.scope});
  final TrainerOverviewScope scope;

  @override
  ConsumerState<_CustomerSheet> createState() => _CustomerSheetState();
}

class _CustomerSheetState extends ConsumerState<_CustomerSheet> {
  Timer? _timer;
  String _query = '';

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    if (trainerOverviewScope(ref.watch(authControllerProvider)) !=
        widget.scope) {
      return const AppSheet(children: []);
    }
    final provider = customerSearchProvider(_query);
    // The trainer's own trainees show their pass; anyone else would start a
    // new cooperation.
    final trainees = {
      for (final trainee
          in ref.watch(traineeOverviewsProvider(widget.scope)).value?.items ??
              const <TraineeOverview>[])
        trainee.customerId: trainee,
    };
    String subtitle(CustomerSummary customer) {
      final kind = customer.isChild
          ? l10n.personalPlanChild
          : l10n.personalPlanAdult;
      final trainee = trainees[customer.id];
      if (trainee == null) return l10n.personalPlanNewCooperationNote(kind);
      return traineePassLine(l10n, traineePersonalPass(trainee));
    }

    return AppSheet(
      kicker: l10n.personalPlanTitle,
      title: l10n.personalPlanChooseCustomer,
      titleSmall: true,
      children: [
        SizedBox(height: ct.spacing.l),
        ClientFormTheme(
          child: TextField(
            key: const Key('personalPlanCustomerSearch'),
            autofocus: true,
            decoration: InputDecoration(
              hintText: l10n.personalPlanSearchCustomer,
              prefixIcon: Icon(
                Icons.search,
                size: ct.sizes.icon,
                color: ct.colors.muted,
              ),
            ),
            onChanged: (value) {
              _timer?.cancel();
              _timer = Timer(const Duration(milliseconds: 300), () {
                if (mounted) setState(() => _query = value.trim());
              });
            },
          ),
        ),
        SizedBox(height: ct.spacing.m),
        ...ref
            .watch(provider)
            .when(
              loading: () => [
                Padding(
                  padding: EdgeInsets.all(ct.spacing.xl),
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (_, _) => [
                ClientErrorState(
                  text: l10n.personalPlanCustomersError,
                  retryLabel: l10n.scheduleRetryButton,
                  onRetry: () => ref.invalidate(provider),
                  scrollable: false,
                ),
              ],
              data: (items) => items.isEmpty
                  ? [Text(l10n.personalPlanNoCustomers, style: ct.text.meta)]
                  : [
                      for (final (i, customer) in items.indexed)
                        AppRow(
                          title: customer.displayName,
                          subtitle: subtitle(customer),
                          horizontalPadding: 0,
                          bottomLine: i == items.length - 1,
                          onTap: () => Navigator.of(context).pop(customer),
                        ),
                    ],
            ),
      ],
    );
  }
}
