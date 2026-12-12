import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile/app/theme/client/client_theme.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

/// What a day of the calendar shows under its number.
class DayMarks {
  const DayMarks({
    this.own = false,
    this.change = false,
    this.substitution = false,
  });

  /// The person has a class or training that day.
  final bool own;

  /// One of their classes that day differs from its usual slot.
  final bool change;

  /// A trainer's substitution that day: one they look for or one they can
  /// take over. Shown like a change.
  final bool substitution;
}

/// How a [MonthDayCell] marks today.
enum TodayMark {
  /// A filled square behind the number (the client's Zajęcia calendar).
  fill,

  /// The number in orange.
  orange,
}

/// One day of a month grid: its number, an ink underline when [selected], a
/// bar under it for an own class and a dot for a change. A `null` [onTap]
/// greys the day out and makes it not tappable.
class MonthDayCell extends StatelessWidget {
  const MonthDayCell({
    super.key,
    required this.date,
    required this.inMonth,
    required this.selected,
    required this.today,
    this.mark,
    this.todayMark = TodayMark.fill,
    required this.onTap,
  });

  final DateTime date;

  /// Whether the day belongs to the month shown; days around it are faint.
  final bool inMonth;
  final bool selected;
  final bool today;
  final DayMarks? mark;
  final TodayMark todayMark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final s = ct.sizes;
    final sp = ct.spacing;
    final l10n = AppLocalizations.of(context);
    final label = DateFormat('EEEE d MMMM', 'pl').format(date);
    final underline = ct.shape.monthSelectedUnderline;
    final enabled = onTap != null;
    final orangeToday = today && todayMark == TodayMark.orange;
    return Semantics(
      button: true,
      // Only a day that cannot be picked says so.
      enabled: enabled ? null : false,
      selected: selected,
      label: today ? '$label, ${l10n.scheduleToday}' : label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            if (today && todayMark == TodayMark.fill)
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: sp.xxs + 1,
                    horizontal: sp.xs,
                  ),
                  child: Center(
                    child: SizedBox(
                      width: s.tapTarget,
                      height: double.infinity,
                      child: ColoredBox(color: c.todayFill),
                    ),
                  ),
                ),
              ),
            // The number sits in the middle of the cell, with or without
            // markers: the room for the underline is mirrored above it.
            Center(
              child: Padding(
                padding: EdgeInsets.only(top: sp.xxs + underline),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${date.day}',
                      style: ct.text.weekDay.copyWith(
                        color: !enabled
                            ? c.faint
                            : orangeToday
                            ? c.orangeText
                            : inMonth
                            ? c.ink
                            : c.faint,
                        fontWeight: selected || today
                            ? ct.text.selectedWeight
                            : null,
                      ),
                    ),
                    SizedBox(height: sp.xxs),
                    Container(
                      width: s.ownMarkerWidth,
                      height: underline,
                      color: selected ? c.ink : Colors.transparent,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: sp.xs + 1,
              height: s.ownMarkerHeight,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: sp.xxs + 1,
                children: [
                  if (mark?.own ?? false)
                    Container(
                      width: s.ownMarkerWidth,
                      height: s.ownMarkerHeight,
                      color: inMonth && enabled ? c.ownMarker : c.faint,
                    ),
                  if ((mark?.change ?? false) || (mark?.substitution ?? false))
                    Container(
                      width: s.changeDot,
                      height: s.changeDot,
                      color: c.orange,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The weeks of [month] from Monday, under a row of weekday names, with the
/// days of the months around it filling the first and last week.
class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.month,
    required this.today,
    required this.onSelect,
    this.selected,
    this.firstDate,
    this.lastDate,
    this.marks = const {},
    this.todayMark = TodayMark.fill,
  });

  /// Any day of the month shown.
  final DateTime month;
  final DateTime today;
  final DateTime? selected;

  /// Days before [firstDate] or after [lastDate] are greyed out.
  final DateTime? firstDate;
  final DateTime? lastDate;

  /// Marks by day (midnight, local time).
  final Map<DateTime, DayMarks> marks;
  final TodayMark todayMark;
  final ValueChanged<DateTime> onSelect;

  static DateTime _day(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final sp = ct.spacing;
    final l10n = AppLocalizations.of(context);
    final first = DateTime(month.year, month.month);
    final gridStart = DateTime(
      first.year,
      first.month,
      first.day - (first.weekday - 1),
    );
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final weeks = ((first.weekday - 1 + days) / 7).ceil();
    final from = firstDate == null ? null : _day(firstDate!);
    final to = lastDate == null ? null : _day(lastDate!);
    final picked = selected == null ? null : _day(selected!);
    final now = _day(today);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (final name in l10n.calendarWeekdaysShort.split(','))
                Expanded(
                  child: Text(
                    name,
                    textAlign: TextAlign.center,
                    style: ct.text.caption,
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: sp.xs),
        for (var w = 0; w < weeks; w++)
          SizedBox(
            height: ct.sizes.monthRowHeight,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final date = DateTime(
                          gridStart.year,
                          gridStart.month,
                          gridStart.day + 7 * w + i,
                        );
                        final allowed =
                            (from == null || !date.isBefore(from)) &&
                            (to == null || !date.isAfter(to));
                        return MonthDayCell(
                          date: date,
                          inMonth: date.month == first.month,
                          selected: date == picked,
                          today: date == now,
                          mark: marks[date],
                          todayMark: todayMark,
                          onTap: allowed ? () => onSelect(date) : null,
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
