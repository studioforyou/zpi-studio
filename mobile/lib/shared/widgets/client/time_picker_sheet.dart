import 'package:flutter/material.dart';
import 'package:mobile/app/theme/client/client_theme.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/app_button.dart';
import 'package:mobile/shared/widgets/client/app_sheet.dart';

/// A time as a picker field shows it: "16:00".
String formatPickerTime(TimeOfDay time) =>
    '${_two(time.hour)}:${_two(time.minute)}';

String _two(int value) => value.toString().padLeft(2, '0');

/// Opens a [TimePickerSheet] and returns the confirmed time, or `null` when
/// the person closes the sheet.
Future<TimeOfDay?> showTimePickerSheet(
  BuildContext context, {
  required TimeOfDay initial,
  int? minuteStep,
  Duration? duration,
  String? title,
}) => showAppSheet<TimeOfDay>(
  context,
  builder: (context) => TimePickerSheet(
    initial: initial,
    minuteStep: minuteStep,
    duration: duration,
    title: title,
    onConfirmed: (time) => Navigator.of(context).pop(time),
  ),
);

/// Two wheels, hours 00–23 and minutes in [minuteStep] steps, with the range
/// "16:00 – 17:00" under them when [duration] is given, and a confirm
/// button.
class TimePickerSheet extends StatefulWidget {
  const TimePickerSheet({
    super.key,
    required this.initial,
    required this.onConfirmed,
    this.minuteStep,
    this.duration,
    this.title,
  });

  /// The time shown first; its minute rounds to the nearest step.
  final TimeOfDay initial;

  /// Minutes between two rows of the minute wheel; from the theme config by
  /// default.
  final int? minuteStep;

  /// How long what starts at the picked time lasts.
  final Duration? duration;

  /// The sheet's title; "Wybierz godzinę" by default.
  final String? title;
  final ValueChanged<TimeOfDay> onConfirmed;

  @override
  State<TimePickerSheet> createState() => _TimePickerSheetState();
}

class _TimePickerSheetState extends State<TimePickerSheet> {
  FixedExtentScrollController? _hoursController;
  FixedExtentScrollController? _minutesController;
  var _step = 1;
  var _hour = 0;
  var _minuteIndex = 0;

  FixedExtentScrollController get _hours => _hoursController!;
  FixedExtentScrollController get _minutes => _minutesController!;

  int get _minuteCount => 60 ~/ _step;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hoursController != null) return;
    final step = widget.minuteStep ?? context.ct.pickers.minuteStep;
    // A step that does not divide the hour would skip minutes unevenly.
    _step = step > 0 && 60 % step == 0 ? step : 1;
    final rounded = (widget.initial.minute / _step).round() * _step;
    _hour = (widget.initial.hour + rounded ~/ 60) % 24;
    _minuteIndex = (rounded % 60) ~/ _step;
    _hoursController = FixedExtentScrollController(initialItem: _hour);
    _minutesController = FixedExtentScrollController(initialItem: _minuteIndex);
  }

  @override
  void dispose() {
    _hoursController?.dispose();
    _minutesController?.dispose();
    super.dispose();
  }

  TimeOfDay get _time => TimeOfDay(hour: _hour, minute: _minuteIndex * _step);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final duration = widget.duration;
    final start = _time;
    final endMinutes =
        start.hour * 60 + start.minute + (duration?.inMinutes ?? 0);
    final end = TimeOfDay(hour: endMinutes ~/ 60 % 24, minute: endMinutes % 60);
    return AppSheet(
      title: widget.title ?? l10n.timePickerTitle,
      titleSmall: true,
      footer: AppButton.primary(
        label: l10n.timePickerConfirm,
        onPressed: () => widget.onConfirmed(_time),
      ),
      children: [
        SizedBox(height: sp.section),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Wheel(
              key: const Key('time-picker-hours'),
              controller: _hours,
              count: 24,
              label: l10n.timePickerHours,
              text: (i) => _two(i),
              onChanged: (i) => setState(() => _hour = i),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: sp.s),
              child: Text(':', style: ct.text.statNumber),
            ),
            _Wheel(
              key: const Key('time-picker-minutes'),
              controller: _minutes,
              count: _minuteCount,
              label: l10n.timePickerMinutes,
              text: (i) => _two(i * _step),
              onChanged: (i) => setState(() => _minuteIndex = i),
            ),
          ],
        ),
        if (duration != null) ...[
          SizedBox(height: sp.m),
          Text(
            l10n.timePickerRange(
              formatPickerTime(start),
              formatPickerTime(end),
            ),
            key: const Key('time-picker-range'),
            textAlign: TextAlign.center,
            style: ct.text.when,
          ),
        ],
      ],
    );
  }
}

/// One looping wheel of [count] rows with the selected one on a band.
class _Wheel extends StatefulWidget {
  const _Wheel({
    super.key,
    required this.controller,
    required this.count,
    required this.label,
    required this.text,
    required this.onChanged,
  });

  final FixedExtentScrollController controller;
  final int count;
  final String label;
  final String Function(int index) text;
  final ValueChanged<int> onChanged;

  @override
  State<_Wheel> createState() => _WheelState();
}

class _WheelState extends State<_Wheel> {
  late int _selected = widget.controller.initialItem % widget.count;

  void _select(int item) {
    final index = item % widget.count;
    if (index == _selected) return;
    setState(() => _selected = index);
    widget.onChanged(index);
  }

  /// Moves the wheel by one row, for screen readers.
  void _step(int by) => widget.controller.animateToItem(
    widget.controller.selectedItem + by,
    duration: context.ct.motion.short,
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final p = ct.pickers;
    final count = widget.count;
    return Semantics(
      container: true,
      label: widget.label,
      value: widget.text(_selected),
      increasedValue: widget.text((_selected + 1) % count),
      decreasedValue: widget.text((_selected - 1 + count) % count),
      onIncrease: () => _step(1),
      onDecrease: () => _step(-1),
      child: ExcludeSemantics(
        child: SizedBox(
          width: p.wheelWidth,
          height: p.wheelRowHeight * p.wheelVisibleRows,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: p.wheelRowHeight,
                decoration: BoxDecoration(
                  color: c.surface,
                  border: p.wheelBandLines
                      ? Border(top: ct.hairline, bottom: ct.hairline)
                      : null,
                ),
              ),
              ListWheelScrollView.useDelegate(
                controller: widget.controller,
                itemExtent: p.wheelRowHeight,
                diameterRatio: p.wheelDiameterRatio,
                physics: const FixedExtentScrollPhysics(),
                onSelectedItemChanged: _select,
                childDelegate: ListWheelChildLoopingListDelegate(
                  children: [
                    for (var i = 0; i < count; i++)
                      Center(
                        child: Text(
                          widget.text(i),
                          style: ct.text.statNumber.copyWith(
                            color: i == _selected ? c.ink : c.muted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
