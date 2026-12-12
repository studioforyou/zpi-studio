import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile/app/theme/client/client_theme.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/app_sheet.dart';
import 'package:mobile/shared/widgets/client/month_grid.dart';
import 'package:mobile/shared/widgets/client/month_nav.dart';

/// A day as a picker field shows it: "pon 23.11".
String formatPickerDate(DateTime date) {
  final weekday = DateFormat('EEE', 'pl').format(date).replaceAll('.', '');
  return '$weekday ${DateFormat('dd.MM', 'pl').format(date)}';
}

/// Opens a [DatePickerSheet] on the month of [initial] and returns the
/// tapped day, or `null` when the person closes the sheet.
Future<DateTime?> showDatePickerSheet(
  BuildContext context, {
  required DateTime initial,
  DateTime? firstDate,
  DateTime? lastDate,
  Map<DateTime, DayMarks> marks = const {},
  String? title,
  DateTime? today,
}) => showAppSheet<DateTime>(
  context,
  builder: (context) => DatePickerSheet(
    initial: initial,
    firstDate: firstDate,
    lastDate: lastDate,
    marks: marks,
    title: title,
    today: today,
    onPicked: (day) => Navigator.of(context).pop(day),
  ),
);

/// A month to pick a day from, with arrows to any other month. Days before
/// [firstDate] or after [lastDate] are greyed out; today is in orange and a
/// day with an own class has a bar under it.
class DatePickerSheet extends StatefulWidget {
  const DatePickerSheet({
    super.key,
    required this.initial,
    required this.onPicked,
    this.firstDate,
    this.lastDate,
    this.marks = const {},
    this.title,
    this.today,
  });

  /// The day selected when the sheet opens; its month is shown first.
  final DateTime initial;
  final DateTime? firstDate;
  final DateTime? lastDate;

  /// Marks by day (midnight, local time).
  final Map<DateTime, DayMarks> marks;

  /// The sheet's title; "Wybierz dzień" by default.
  final String? title;

  /// The current day; the device's date by default.
  final DateTime? today;
  final ValueChanged<DateTime> onPicked;

  @override
  State<DatePickerSheet> createState() => _DatePickerSheetState();
}

class _DatePickerSheetState extends State<DatePickerSheet> {
  late DateTime _month = DateTime(widget.initial.year, widget.initial.month);

  bool _allowed(DateTime month) {
    final first = widget.firstDate;
    final last = widget.lastDate;
    final end = DateTime(month.year, month.month + 1, 0);
    return (first == null ||
            !end.isBefore(DateTime(first.year, first.month))) &&
        (last == null || !month.isAfter(last));
  }

  void _go(int step) =>
      setState(() => _month = DateTime(_month.year, _month.month + step));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final previous = DateTime(_month.year, _month.month - 1);
    final next = DateTime(_month.year, _month.month + 1);
    return AppSheet(
      title: widget.title ?? l10n.datePickerTitle,
      titleSmall: true,
      children: [
        SizedBox(height: ct.spacing.s),
        MonthNav(
          month: _month,
          previousTooltip: l10n.calendarPreviousMonth,
          nextTooltip: l10n.calendarNextMonth,
          onPrevious: _allowed(previous) ? () => _go(-1) : null,
          onNext: _allowed(next) ? () => _go(1) : null,
        ),
        SizedBox(height: ct.spacing.s),
        MonthGrid(
          month: _month,
          today: widget.today ?? DateTime.now(),
          selected: widget.initial,
          firstDate: widget.firstDate,
          lastDate: widget.lastDate,
          marks: widget.marks,
          todayMark: TodayMark.orange,
          onSelect: widget.onPicked,
        ),
      ],
    );
  }
}
