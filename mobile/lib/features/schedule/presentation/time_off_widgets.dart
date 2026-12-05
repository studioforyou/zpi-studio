import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/schedule/data/time_off_api.dart';
import 'package:mobile/features/schedule/presentation/widgets/time_off_substitution_selection.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// A period can last at most 366 days.
const _maxLength = Duration(days: 366);

String timeOffKindLabel(
  AppLocalizations l10n,
  TimeOffKind kind, {
  bool short = false,
}) => switch (kind) {
  TimeOffKind.vacation => l10n.timeOffKindVacation,
  TimeOffKind.sickLeave =>
    short ? l10n.timeOffKindSickLeaveShort : l10n.timeOffKindSickLeave,
  TimeOffKind.unavailable =>
    short ? l10n.timeOffKindUnavailableShort : l10n.timeOffKindUnavailable,
};

String timeOffStatusLabel(AppLocalizations l10n, TimeOffStatus status) =>
    switch (status) {
      TimeOffStatus.requested => l10n.timeOffStatusRequested,
      TimeOffStatus.approved => l10n.timeOffStatusApproved,
      TimeOffStatus.rejected => l10n.timeOffStatusRejected,
      TimeOffStatus.cancelled => l10n.timeOffStatusCancelled,
    };

final _weekdayDate = DateFormat('EEE d.MM', 'pl');
final _time = DateFormat('H:mm');
final _dateTime = DateFormat('d.MM, H:mm', 'pl');

/// The period as the trainer knows it: „cz 19.11 – pt 20.11 (2 dni)”,
/// „wt 17.11, 17:00–19:00” or „pt 3.10”.
String formatTimeOffPeriod(
  AppLocalizations l10n,
  DateTime startsAt,
  DateTime endsAt,
) {
  final wholeDays =
      startsAt.hour == 0 &&
      startsAt.minute == 0 &&
      endsAt.hour == 0 &&
      endsAt.minute == 0;
  if (wholeDays) {
    final first = DateUtils.dateOnly(startsAt);
    final last = _addDays(DateUtils.dateOnly(endsAt), -1);
    final count = _daysBetween(first, last) + 1;
    return count <= 1
        ? l10n.timeOffWholeDay(_weekdayDate.format(first))
        : l10n.timeOffDays(
            _weekdayDate.format(first),
            _weekdayDate.format(last),
            count,
          );
  }
  if (DateUtils.isSameDay(startsAt, endsAt)) {
    return l10n.timeOffSameDay(
      _weekdayDate.format(startsAt),
      _time.format(startsAt),
      _time.format(endsAt),
    );
  }
  return l10n.timeOffRange(
    '${_weekdayDate.format(startsAt)} ${_time.format(startsAt)}',
    '${_weekdayDate.format(endsAt)} ${_time.format(endsAt)}',
  );
}

String timeOffErrorMessage(Object error, AppLocalizations l10n) {
  if (error is TimeOffApiException) {
    switch (error.code) {
      case 'VERSION_CONFLICT':
        return l10n.timeOffCoverChanged;
      case 'TIME_OFF_OVERLAP':
        return l10n.timeOffErrorOverlap;
      case 'TIME_OFF_ALREADY_DECIDED' || 'TIME_OFF_NOT_CANCELLABLE':
        return l10n.timeOffErrorDecided;
    }
  }
  if (error is ApiException) {
    return switch (error.statusCode) {
      null => l10n.timeOffErrorNetwork,
      400 => l10n.timeOffErrorInvalid,
      409 => l10n.timeOffErrorOverlap,
      _ => l10n.timeOffErrorGeneric,
    };
  }
  return l10n.timeOffErrorGeneric;
}

/// The status of a request as a coloured dot and label.
class TimeOffStatusDot extends StatelessWidget {
  const TimeOffStatusDot({super.key, required this.status, this.short = false});

  final TimeOffStatus status;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return StatusDot(
      label: short && status == TimeOffStatus.requested
          ? l10n.timeOffStatusRequestedShort
          : timeOffStatusLabel(l10n, status),
      tone: switch (status) {
        TimeOffStatus.requested => StatusTone.warning,
        TimeOffStatus.approved => StatusTone.ok,
        TimeOffStatus.rejected || TimeOffStatus.cancelled => StatusTone.off,
      },
    );
  }
}

/// What the time-off sheet works on: a new request (starting on [day]) or a
/// change of a waiting one.
sealed class TimeOffEditorTarget {
  const TimeOffEditorTarget();
}

class NewTimeOff extends TimeOffEditorTarget {
  const NewTimeOff({required this.day});

  final DateTime day;
}

class EditTimeOff extends TimeOffEditorTarget {
  const EditTimeOff(this.timeOff);

  final TimeOff timeOff;
}

/// Opens the time-off form as a sheet; returns the confirmation to show.
Future<String?> showTimeOffEditor(
  BuildContext context, {
  required String accountId,
  required TimeOffEditorTarget target,
  required DateTime now,
}) => showAppSheet<String>(
  context,
  builder: (_) => EarlierLayouts.off(
    child: ClientFormTheme(
      child: TimeOffEditorSheet(accountId: accountId, target: target, now: now),
    ),
  ),
);

/// Requests time off or changes a waiting request. Shows the events the
/// trainer runs in that period. Pops with the confirmation to show.
class TimeOffEditorSheet extends ConsumerStatefulWidget {
  const TimeOffEditorSheet({
    super.key,
    required this.accountId,
    required this.target,
    required this.now,
  });

  final String accountId;
  final TimeOffEditorTarget target;

  /// The current moment; requests that already ended are refused.
  final DateTime now;

  @override
  ConsumerState<TimeOffEditorSheet> createState() => _TimeOffEditorSheetState();
}

class _TimeOffEditorSheetState extends ConsumerState<TimeOffEditorSheet> {
  List<String>? _substitutionEventIds;
  late TimeOffKind _kind;
  late bool _wholeDays;
  late DateTime _from;
  late DateTime _to;
  late TimeOfDay _start;
  late TimeOfDay _end;
  late final TextEditingController _reason;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    switch (widget.target) {
      case EditTimeOff(:final timeOff):
        _kind = timeOff.kind;
        _wholeDays = timeOff.isWholeDays;
        _from = DateUtils.dateOnly(timeOff.startsAt);
        _to = timeOff.isWholeDays
            ? _addDays(DateUtils.dateOnly(timeOff.endsAt), -1)
            : DateUtils.dateOnly(timeOff.startsAt);
        _start = TimeOfDay.fromDateTime(timeOff.startsAt);
        _end = TimeOfDay.fromDateTime(timeOff.endsAt);
        _reason = TextEditingController(text: timeOff.reason ?? '');
      case NewTimeOff(:final day):
        _kind = TimeOffKind.vacation;
        _wholeDays = true;
        _from = day;
        _to = day;
        _start = const TimeOfDay(hour: 8, minute: 0);
        _end = const TimeOfDay(hour: 12, minute: 0);
        _reason = TextEditingController();
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  bool get _editing => widget.target is EditTimeOff;

  ({DateTime startsAt, DateTime endsAt}) get _period => _wholeDays
      ? (startsAt: _from, endsAt: _addDays(_to, 1))
      : (
          startsAt: DateTime(
            _from.year,
            _from.month,
            _from.day,
            _start.hour,
            _start.minute,
          ),
          endsAt: DateTime(
            _from.year,
            _from.month,
            _from.day,
            _end.hour,
            _end.minute,
          ),
        );

  String? _validate(AppLocalizations l10n) {
    final period = _period;
    if (!period.endsAt.isAfter(period.startsAt)) {
      return l10n.timeOffFormEndBeforeStart;
    }
    if (!period.endsAt.isAfter(widget.now)) {
      return l10n.timeOffFormInPast;
    }
    if (period.endsAt.difference(period.startsAt) > _maxLength) {
      return l10n.timeOffFormTooLong;
    }
    return null;
  }

  Future<void> _save(AppLocalizations l10n) async {
    final invalid = _validate(l10n);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    if (_substitutionEventIds == null) return;
    final period = _period;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = ref.read(timeOffApiProvider);
    try {
      switch (widget.target) {
        case EditTimeOff(:final timeOff):
          await api.update(
            timeOff.id,
            kind: _kind,
            startsAt: period.startsAt,
            endsAt: period.endsAt,
            reason: _reason.text,
            substitutionEventIds: _substitutionEventIds,
            version: timeOff.version,
          );
        case NewTimeOff():
          await api.request(
            kind: _kind,
            startsAt: period.startsAt,
            endsAt: period.endsAt,
            reason: _reason.text,
            substitutionEventIds: _substitutionEventIds,
          );
      }
      ref.invalidate(ownTimeOffProvider(widget.accountId));
      if (mounted) {
        Navigator.of(
          context,
        ).pop(_editing ? l10n.timeOffChanged : l10n.timeOffSent);
      }
    } catch (e) {
      ref.invalidate(timeOffSubstitutionOptionsProvider);
      ref.invalidate(ownTimeOffProvider(widget.accountId));
      if (mounted) {
        setState(() {
          _busy = false;
          _error = timeOffErrorMessage(e, l10n);
        });
      }
    }
  }

  Future<void> _pickDate({required bool from}) async {
    final today = DateUtils.dateOnly(widget.now);
    final current = from ? _from : _to;
    final first = from || !_wholeDays ? today : _from;
    final picked = await showDatePickerSheet(
      context,
      firstDate: first,
      lastDate: _addDays(today, 730),
      today: today,
      initial: current.isBefore(first) ? first : current,
    );
    if (picked != null && mounted) {
      setState(() {
        if (from) {
          _from = picked;
          if (_to.isBefore(picked)) {
            _to = picked;
          }
        } else {
          _to = picked;
        }
        _error = null;
      });
    }
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePickerSheet(
      context,
      initial: start ? _start : _end,
    );
    if (picked != null && mounted) {
      setState(() {
        if (start) {
          _start = picked;
        } else {
          _end = picked;
        }
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final period = _period;
    final valid = _validate(l10n) == null;
    Widget label(String text) => Padding(
      padding: EdgeInsets.only(top: sp.l, bottom: sp.s),
      child: Text(text, style: ct.text.fieldLabelAbove),
    );
    Widget field(String text, Widget picker) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [label(text), picker],
      ),
    );

    return AppSheet(
      title: l10n.timeOffFormTitle,
      footer: AppButton.primary(
        key: const Key('time-off-submit'),
        label: _editing ? l10n.timeOffFormSaveChanges : l10n.timeOffFormSubmit,
        loading: _busy,
        onPressed: _busy || (valid && _substitutionEventIds == null)
            ? null
            : () => _save(l10n),
      ),
      children: [
        label(l10n.timeOffFormKind),
        IgnorePointer(
          ignoring: _busy,
          child: AppSegmented<TimeOffKind>(
            key: const Key('time-off-kind'),
            segments: [
              for (final kind in TimeOffKind.values)
                AppSegment(kind, timeOffKindLabel(l10n, kind, short: true)),
            ],
            selected: _kind,
            onChanged: (kind) => setState(() => _kind = kind),
          ),
        ),
        label(l10n.timeOffFormPeriod),
        IgnorePointer(
          ignoring: _busy,
          child: AppSegmented<bool>(
            key: const Key('time-off-whole-days'),
            segments: [
              AppSegment(true, l10n.timeOffFormWholeDays),
              AppSegment(false, l10n.timeOffFormPartOfDay),
            ],
            selected: _wholeDays,
            onChanged: (wholeDays) => setState(() {
              _wholeDays = wholeDays;
              _error = null;
            }),
          ),
        ),
        if (_wholeDays)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: sp.m,
            children: [
              field(
                l10n.timeOffFormFrom,
                PickerField(
                  key: const Key('time-off-from'),
                  title: formatPickerDate(_from),
                  onTap: _busy ? null : () => _pickDate(from: true),
                ),
              ),
              field(
                l10n.timeOffFormTo,
                PickerField(
                  key: const Key('time-off-to'),
                  title: formatPickerDate(_to),
                  onTap: _busy ? null : () => _pickDate(from: false),
                ),
              ),
            ],
          )
        else ...[
          label(l10n.timeOffFormDay),
          PickerField(
            key: const Key('time-off-day'),
            title: formatPickerDate(_from),
            onTap: _busy ? null : () => _pickDate(from: true),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: sp.m,
            children: [
              field(
                l10n.timeOffFormFrom,
                PickerField(
                  key: const Key('time-off-start'),
                  title: _time.format(period.startsAt),
                  onTap: _busy ? null : () => _pickTime(start: true),
                ),
              ),
              field(
                l10n.timeOffFormTo,
                PickerField(
                  key: const Key('time-off-end'),
                  title: _time.format(period.endsAt),
                  onTap: _busy ? null : () => _pickTime(start: false),
                ),
              ),
            ],
          ),
        ],
        label(l10n.timeOffFormReason),
        TextField(
          key: const Key('time-off-reason'),
          controller: _reason,
          enabled: !_busy,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(counterText: ''),
        ),
        if (valid)
          Padding(
            padding: EdgeInsets.only(top: sp.section),
            child: TimeOffSubstitutionSelection(
              accountId: widget.accountId,
              from: period.startsAt,
              to: period.endsAt,
              timeOffId: switch (widget.target) {
                EditTimeOff(:final timeOff) => timeOff.id,
                _ => null,
              },
              enabled: !_busy,
              onChanged: (ids, _) {
                if (mounted) setState(() => _substitutionEventIds = ids);
              },
            ),
          ),
        if (_error case final error?)
          Padding(
            padding: EdgeInsets.only(top: sp.l),
            child: Text(
              error,
              style: ct.text.meta.copyWith(color: ct.colors.orangeText),
            ),
          ),
      ],
    );
  }
}

/// What the trainer chose in the details sheet./// What the trainer chose in the details sheet.
enum TimeOffDetailsAction { edit, cancel }

/// Details of a tapped time-off block with what can still be done with it:
/// a request can be changed or withdrawn, approved time off only cancelled.
class TimeOffDetailsSheet extends StatelessWidget {
  const TimeOffDetailsSheet({
    super.key,
    required this.timeOff,
    required this.now,
  });

  final TimeOff timeOff;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final decidedBy = timeOff.decidedAt == null
        ? null
        : l10n.timeOffDetailsDecided(
            timeOff.decidedByName ?? l10n.timeOffDetailsStudio,
            _dateTime.format(timeOff.decidedAt!),
          );
    final requested = timeOff.status == TimeOffStatus.requested;
    final cancellable = timeOff.isCancellable(now);
    void pop(TimeOffDetailsAction action) => Navigator.of(context).pop(action);

    return AppSheet(
      title: timeOffKindLabel(l10n, timeOff.kind),
      subtitleWidget: Align(
        alignment: Alignment.centerLeft,
        child: TimeOffStatusDot(status: timeOff.status),
      ),
      footer: !cancellable
          ? null
          : requested
          ? AppButtonPair(
              first: AppButton(
                kind: AppButtonKind.destructive,
                label: l10n.timeOffWithdraw,
                onPressed: () => pop(TimeOffDetailsAction.cancel),
              ),
              second: AppButton.primary(
                label: l10n.timeOffEdit,
                onPressed: () => pop(TimeOffDetailsAction.edit),
              ),
            )
          : AppButton(
              kind: AppButtonKind.destructive,
              expand: true,
              label: l10n.timeOffCancel,
              onPressed: () => pop(TimeOffDetailsAction.cancel),
            ),
      children: [
        SheetKeyValues(
          entries: [
            SheetKeyValues.text(
              l10n.timeOffDetailsWhen,
              formatTimeOffPeriod(l10n, timeOff.startsAt, timeOff.endsAt),
            ),
            if (timeOff.reason case final reason?)
              SheetKeyValues.text(l10n.timeOffDetailsReason, reason),
            if (timeOff.decisionNote case final note?)
              SheetKeyValues.text(l10n.timeOffDetailsNote, note),
            if (decidedBy != null)
              SheetKeyValues.text(
                timeOff.status == TimeOffStatus.rejected
                    ? l10n.timeOffDetailsRejectedBy
                    : l10n.timeOffDetailsApprovedBy,
                decidedBy,
              ),
            if (requested)
              SheetKeyValues.text(
                l10n.timeOffDetailsRequested,
                _dateTime.format(timeOff.requestedAt),
              ),
          ],
        ),
        TimeOffSubstitutionSummary(timeOffId: timeOff.id),
        if (cancellable && !requested) SheetWarning(l10n.timeOffApprovedHint),
        SizedBox(height: ct.spacing.xs),
      ],
    );
  }
}

/// Asks before withdrawing a request or cancelling approved time off;
/// returns `true` when the trainer confirms.
Future<bool?> showTimeOffCancelSheet(BuildContext context, TimeOff timeOff) =>
    showAppSheet<bool>(
      context,
      builder: (_) => TimeOffCancelSheet(timeOff: timeOff),
    );

class TimeOffCancelSheet extends StatelessWidget {
  const TimeOffCancelSheet({super.key, required this.timeOff});

  final TimeOff timeOff;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final requested = timeOff.status == TimeOffStatus.requested;
    final period = formatTimeOffPeriod(l10n, timeOff.startsAt, timeOff.endsAt);
    return AppSheet(
      title: requested ? l10n.timeOffWithdrawTitle : l10n.timeOffCancelTitle,
      titleSmall: true,
      showClose: false,
      children: [
        SizedBox(height: sp.m),
        Text(
          requested
              ? l10n.timeOffWithdrawText(period)
              : l10n.timeOffCancelText(period),
          style: ct.text.body,
        ),
        if (!requested) SheetWarning(l10n.timeOffCoverCancelHint),
        SizedBox(height: sp.xl),
        AppButtonPair(
          first: AppButton(
            label: l10n.timeOffDialogBack,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          second: AppButton(
            kind: AppButtonKind.destructive,
            label: requested ? l10n.timeOffWithdraw : l10n.timeOffCancel,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ),
      ],
    );
  }
}

DateTime _addDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
