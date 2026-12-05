import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// What a day of the calendar shows under its number.
class DayMarks {
  const DayMarks({this.own = false, this.change = false});

  /// The person has a class or training that day.
  final bool own;

  /// One of their classes that day differs from its usual slot.
  final bool change;
}

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

/// Monday of the week of [date].
DateTime weekStart(DateTime date) =>
    _day(date).subtract(Duration(days: date.weekday - 1));

/// [date] moved by [days] calendar days, safe across daylight saving changes.
DateTime addDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

/// How far a drag has to go to open the whole month.
const _dragDistance = 300.0;

/// How long the strip takes to open or close all the way.
const _settleDuration = Duration(milliseconds: 380);

/// The week strip that expands into the month grid, with a tap on the chevron
/// or by pulling it down; the month follows the finger. Sliding a finger along
/// the week picks the day under it. The strip keeps the weekday when it moves
/// a week; the month keeps the day of the month.
class CalendarStrip extends StatefulWidget {
  const CalendarStrip({
    super.key,
    required this.selected,
    required this.today,
    required this.expanded,
    required this.marks,
    required this.onSelect,
    required this.onExpandedChanged,
    this.progress,
  });

  final DateTime selected;
  final DateTime today;

  /// Whether the month is open, or opening under the finger.
  final bool expanded;

  /// Marks by day (midnight, local time).
  final Map<DateTime, DayMarks> marks;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<bool> onExpandedChanged;

  /// Receives how far the month is open, 0 (week) to 1 (month), on every
  /// frame, so that the screen can fold what is under the strip with it.
  final ValueNotifier<double>? progress;

  @override
  State<CalendarStrip> createState() => _CalendarStripState();
}

class _CalendarStripState extends State<CalendarStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController(
    vsync: this,
    value: widget.expanded ? 1 : 0,
  )..addListener(_onProgress);

  bool _dragging = false;

  /// While a finger slides along the week: the day it touched down on, where
  /// it touched down and how wide one day's step is.
  DateTime? _scrubOrigin;
  double _scrubStartX = 0;
  double _scrubStep = 0;

  /// The seven day cells of the week strip, to find the day under a finger.
  final _cellKeys = List.generate(7, (_) => GlobalKey());

  @override
  void didUpdateWidget(CalendarStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.expanded != widget.expanded) {
      _settle(widget.expanded ? 1 : 0);
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _onProgress() => widget.progress?.value = _open.value;

  /// Animates to the week (0) or the month (1) and tells the screen.
  void _settle(double target) {
    final distance = (target - _open.value).abs();
    if (distance > 0) {
      _open.animateTo(
        target,
        duration: _settleDuration * distance,
        curve: Curves.easeOutCubic,
      );
    }
    final expanded = target == 1;
    if (expanded != widget.expanded) widget.onExpandedChanged(expanded);
  }

  void _toggle() => _settle(widget.expanded ? 0 : 1);

  void _onDragStart(DragStartDetails _) {
    _dragging = true;
    _open.stop();
    // The month's markers load while the finger opens it.
    if (!widget.expanded) widget.onExpandedChanged(true);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _open.value = (_open.value + details.primaryDelta! / _dragDistance).clamp(
      0.0,
      1.0,
    );
  }

  void _onDragEnd(DragEndDetails details) {
    _dragging = false;
    final velocity = details.primaryVelocity ?? 0;
    final target = velocity > 200
        ? 1.0
        : velocity < -200
        ? 0.0
        : (_open.value > 0.5 ? 1.0 : 0.0);
    final distance = (target - _open.value).abs();
    if (distance > 0) {
      _open.animateTo(
        target,
        duration: _settleDuration * distance,
        curve: Curves.easeOutCubic,
      );
    }
    widget.onExpandedChanged(target == 1);
  }

  /// The week strip follows a finger sliding along it, day by day, until it
  /// lets go; weeks change with the arrows. The month changes with a swipe.
  ///
  /// The slide starts on the day where the finger touched down, which is
  /// selected right away. From there each day's width of movement is one day,
  /// measured from the touch point with steps fixed when the slide starts, so
  /// the selection does not jump while the wider selected cell moves.
  void _onScrubStart(DragStartDetails details) {
    if (widget.expanded || _open.value > 0) return;
    final x = details.globalPosition.dx;
    final rects = [
      for (final key in _cellKeys)
        if (key.currentContext?.findRenderObject() case final RenderBox box
            when box.attached)
          box.localToGlobal(Offset.zero) & box.size,
    ];
    if (rects.length != 7) return;
    var index = rects.indexWhere((rect) => x < rect.right);
    if (index < 0) index = 6;
    final start = weekStart(_day(widget.selected));
    _scrubOrigin = addDays(start, index);
    _scrubStartX = x;
    _scrubStep = (rects.last.right - rects.first.left) / 7;
    _scrubTo(_scrubOrigin!);
  }

  void _onScrubUpdate(DragUpdateDetails details) {
    final origin = _scrubOrigin;
    if (origin == null || _scrubStep <= 0) return;
    final start = weekStart(origin);
    final steps = ((details.globalPosition.dx - _scrubStartX) / _scrubStep)
        .round();
    final offset = (origin.difference(start).inDays + steps).clamp(0, 6);
    _scrubTo(addDays(start, offset));
  }

  void _scrubTo(DateTime day) {
    if (day == _day(widget.selected)) return;
    HapticFeedback.selectionClick();
    widget.onSelect(day);
  }

  void _onScrubEnd(DragEndDetails details) {
    if (_scrubOrigin != null) {
      _scrubOrigin = null;
      return;
    }
    if (!widget.expanded) return;
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < 200) return;
    _move(velocity < 0 ? 1 : -1);
  }

  void _move(int step) {
    final selected = widget.selected;
    if (widget.expanded) {
      final month = DateTime(selected.year, selected.month + step);
      final last = DateUtils.getDaysInMonth(month.year, month.month);
      widget.onSelect(
        DateTime(
          month.year,
          month.month,
          selected.day > last ? last : selected.day,
        ),
      );
    } else {
      widget.onSelect(addDays(selected, 7 * step));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final l10n = AppLocalizations.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      // Drags count from where the finger touched down.
      dragStartBehavior: DragStartBehavior.down,
      onVerticalDragStart: _onDragStart,
      onVerticalDragUpdate: _onDragUpdate,
      onVerticalDragEnd: _onDragEnd,
      onVerticalDragCancel: () => _onDragEnd(DragEndDetails()),
      onHorizontalDragStart: _onScrubStart,
      onHorizontalDragUpdate: _onScrubUpdate,
      onHorizontalDragEnd: _onScrubEnd,
      onHorizontalDragCancel: () => _scrubOrigin = null,
      child: AnimatedBuilder(
        animation: _open,
        builder: (context, _) => Column(
          children: [
            _calendar(context, _open.value),
            Semantics(
              button: true,
              label: widget.expanded
                  ? l10n.calendarCollapse
                  : l10n.calendarExpand,
              excludeSemantics: true,
              child: InkWell(
                onTap: _toggle,
                child: SizedBox(
                  height: ct.sizes.tapTarget - ct.spacing.m,
                  width: double.infinity,
                  child: Transform.rotate(
                    angle: math.pi * _open.value,
                    child: Icon(
                      Icons.expand_more,
                      color: ct.colors.muted,
                      size: ct.sizes.icon,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<String> _weekdays(AppLocalizations l10n) =>
      l10n.calendarWeekdaysShort.split(',');

  Widget _arrow(BuildContext context, IconData icon, String tooltip, int step) {
    final ct = context.ct;
    return SizedBox(
      width: ct.sizes.iconButton,
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        icon: Icon(icon, color: ct.colors.muted, size: ct.sizes.icon),
        onPressed: () => _move(step),
      ),
    );
  }

  /// A month arrow beside the title, shown as the month opens.
  Widget _monthArrow(
    BuildContext context,
    double p,
    IconData icon,
    String tooltip,
    int step,
  ) => Opacity(
    opacity: p,
    child: IgnorePointer(
      ignoring: p < 0.5,
      child: ExcludeSemantics(
        excluding: p < 0.5,
        child: SizedBox(
          width: context.ct.sizes.iconButton,
          child: OverflowBox(
            maxHeight: context.ct.sizes.tapTarget,
            child: _arrow(context, icon, tooltip, step),
          ),
        ),
      ),
    ),
  );

  /// Folds [child] to nothing at [t] = 0 and fades it in up to 1.
  Widget _grow(double t, Widget child) {
    if (t <= 0) return const SizedBox.shrink();
    return ClipRect(
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: t,
        child: Opacity(opacity: t, child: child),
      ),
    );
  }

  /// The month grid around the selected week. At [p] = 0 only the selected
  /// week shows, as the week strip; the other rows, the month title and the
  /// legend grow in as [p] goes to 1.
  Widget _calendar(BuildContext context, double p) {
    final ct = context.ct;
    final sp = ct.spacing;
    final l10n = AppLocalizations.of(context);
    final names = _weekdays(l10n);
    final selected = widget.selected;
    final first = DateTime(selected.year, selected.month);
    final gridStart = weekStart(first);
    final last = DateTime(
      selected.year,
      selected.month,
      DateUtils.getDaysInMonth(selected.year, selected.month),
    );
    final weeks = (last.difference(gridStart).inDays ~/ 7) + 1;
    final selectedWeek = weekStart(_day(selected));
    // The year only when it is not this year's month.
    final title = DateFormat(
      first.year == widget.today.year ? 'LLLL' : 'LLLL yyyy',
      'pl',
    ).format(first);
    final titleStyle = TextStyle.lerp(
      ct.text.monthLabel,
      ct.text.monthTitle,
      p,
    )!;
    final textScaler = MediaQuery.textScalerOf(context);
    final labelHeight =
        textScaler.scale(ct.text.monthLabel.fontSize!) *
        (ct.text.monthLabel.height ?? 1.2);
    return Column(
      children: [
        // The month of the selected day: a label over the week that grows
        // into the month's title, its arrows fading in, as the month opens.
        Padding(
          padding: EdgeInsets.symmetric(horizontal: sp.s),
          child: ClipRect(
            child: SizedBox(
              height: lerpDouble(labelHeight, ct.sizes.tapTarget, p),
              child: Row(
                children: [
                  _monthArrow(
                    context,
                    p,
                    Icons.chevron_left,
                    l10n.calendarPreviousMonth,
                    -1,
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title.characters.first.toUpperCase() +
                            title.characters.skip(1).toString(),
                        key: const Key('calendar-month'),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: titleStyle,
                      ),
                    ),
                  ),
                  _monthArrow(
                    context,
                    p,
                    Icons.chevron_right,
                    l10n.calendarNextMonth,
                    1,
                  ),
                ],
              ),
            ),
          ),
        ),
        _grow(
          p,
          Padding(
            padding: EdgeInsets.symmetric(horizontal: sp.s),
            child: Column(
              children: [
                SizedBox(height: sp.s),
                Row(
                  children: [
                    for (final name in names)
                      Expanded(
                        child: Text(
                          name,
                          textAlign: TextAlign.center,
                          style: ct.text.caption,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: sp.xs),
              ],
            ),
          ),
        ),
        for (var w = 0; w < weeks; w++)
          if (addDays(gridStart, 7 * w) == selectedWeek)
            _selectedWeek(context, selectedWeek, p)
          else
            _grow(
              p,
              Padding(
                padding: EdgeInsets.symmetric(horizontal: sp.s),
                child: _monthRow(context, addDays(gridStart, 7 * w), false),
              ),
            ),
        _grow(
          p,
          Padding(
            padding: EdgeInsets.only(top: sp.s),
            child: _legend(context),
          ),
        ),
      ],
    );
  }

  /// The selected week: the strip with big numbers at [p] = 0, a row of the
  /// month at 1, cross-faded in between.
  Widget _selectedWeek(BuildContext context, DateTime start, double p) {
    final ct = context.ct;
    final height = lerpDouble(
      _weekHeight(context),
      ct.sizes.monthRowHeight,
      p,
    )!;
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          if (p < 1)
            Positioned.fill(
              child: Opacity(
                opacity: 1 - p,
                child: IgnorePointer(
                  ignoring: p > 0.5,
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: _weekHeight(context),
                    maxHeight: _weekHeight(context),
                    child: _week(context, start),
                  ),
                ),
              ),
            ),
          if (p > 0)
            Positioned.fill(
              child: Opacity(
                opacity: p,
                child: IgnorePointer(
                  ignoring: p <= 0.5,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: ct.spacing.s),
                      child: _monthRow(context, start, true),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The week strip's height, grown with the client font scale and the
  /// system text size.
  double _weekHeight(BuildContext context) {
    final ct = context.ct;
    return MediaQuery.textScalerOf(
      context,
    ).scale(ct.sizes.weekStripHeight * ct.typography.fontScale);
  }

  Widget _week(BuildContext context, DateTime start) {
    final ct = context.ct;
    final c = ct.colors;
    final l10n = AppLocalizations.of(context);
    final names = _weekdays(l10n);
    final day = _day(widget.selected);
    return Padding(
      padding: EdgeInsets.only(top: ct.spacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _arrow(context, Icons.chevron_left, l10n.calendarPreviousWeek, -1),
          for (var i = 0; i < 7; i++)
            Builder(
              builder: (context) {
                final date = addDays(start, i);
                final isSelected = date == day;
                final own = widget.marks[date]?.own ?? false;
                final label = DateFormat('EEEE d MMMM', 'pl').format(date);
                return Expanded(
                  key: _cellKeys[i],
                  flex: isSelected ? 2 : 1,
                  child: Semantics(
                    button: true,
                    selected: isSelected,
                    label: date == _day(widget.today)
                        ? '$label, ${l10n.scheduleToday}'
                        : label,
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () => widget.onSelect(date),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            names[i],
                            style: ct.text.caption.copyWith(
                              color: isSelected ? c.ink : c.muted,
                            ),
                          ),
                          SizedBox(height: ct.spacing.xxs),
                          // The underline is as wide as the number.
                          IntrinsicWidth(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '${date.day}',
                                  maxLines: 1,
                                  textAlign: TextAlign.center,
                                  style: isSelected
                                      ? ct.text.weekDaySelected
                                      : ct.text.stripDay.copyWith(
                                          color: own ? c.muted : c.faint,
                                        ),
                                ),
                                SizedBox(height: ct.spacing.s),
                                Container(
                                  height: ct.shape.selectedDayUnderline,
                                  color: isSelected
                                      ? c.orange
                                      : Colors.transparent,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          _arrow(context, Icons.chevron_right, l10n.calendarNextWeek, 1),
        ],
      ),
    );
  }

  Widget _monthRow(BuildContext context, DateTime start, bool selectedWeek) {
    final ct = context.ct;
    return Container(
      height: ct.sizes.monthRowHeight,
      color: selectedWeek ? ct.colors.surface : null,
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(child: _monthCell(context, addDays(start, i))),
        ],
      ),
    );
  }

  Widget _monthCell(BuildContext context, DateTime date) {
    final ct = context.ct;
    final c = ct.colors;
    final s = ct.sizes;
    final sp = ct.spacing;
    final inMonth = date.month == widget.selected.month;
    final isSelected = date == _day(widget.selected);
    final isToday = date == _day(widget.today);
    final mark = widget.marks[date];
    final l10n = AppLocalizations.of(context);
    final label = DateFormat('EEEE d MMMM', 'pl').format(date);
    final underline = ct.shape.monthSelectedUnderline;
    return Semantics(
      button: true,
      selected: isSelected,
      label: isToday ? '$label, ${l10n.scheduleToday}' : label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => widget.onSelect(date),
        child: Stack(
          children: [
            if (isToday)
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
                        color: inMonth ? c.ink : c.faint,
                        fontWeight: isSelected || isToday
                            ? ct.text.selectedWeight
                            : null,
                      ),
                    ),
                    SizedBox(height: sp.xxs),
                    Container(
                      width: s.ownMarkerWidth,
                      height: underline,
                      color: isSelected ? c.ink : Colors.transparent,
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
                      color: inMonth ? c.ownMarker : c.faint,
                    ),
                  if (mark?.change ?? false)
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

  Widget _legend(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final s = ct.sizes;
    final l10n = AppLocalizations.of(context);
    Widget item(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: ct.spacing.s - 2),
        Text(label, style: ct.text.lineLabel),
      ],
    );
    return ExcludeSemantics(
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: ct.spacing.l,
        children: [
          item(
            Container(
              width: s.ownMarkerWidth - 2,
              height: s.ownMarkerHeight,
              color: c.ownMarker,
            ),
            l10n.calendarLegendOwn,
          ),
          item(
            Container(width: s.changeDot, height: s.changeDot, color: c.orange),
            l10n.calendarLegendChange,
          ),
        ],
      ),
    );
  }
}
