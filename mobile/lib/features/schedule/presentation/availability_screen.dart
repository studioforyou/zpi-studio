import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/schedule/data/availability_api.dart';
import 'package:mobile/features/schedule/data/time_off_api.dart';
import 'package:mobile/features/schedule/presentation/time_off_widgets.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Today's date without time; overridden in tests.
final availabilityTodayProvider = Provider<DateTime>(
  (ref) => DateUtils.dateOnly(DateTime.now()),
);

/// The current moment, for what time off can still be changed; overridden in
/// tests.
final availabilityNowProvider = Provider<DateTime>((ref) => DateTime.now());

/// A day the trainer picked in "Moje urlopy" for the calendar to show.
final availabilityFocusProvider =
    NotifierProvider<AvailabilityFocus, DateTime?>(AvailabilityFocus.new);

class AvailabilityFocus extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void show(DateTime day) => state = day;

  void clear() => state = null;
}

/// The trainer's working hours, one week at a time: a column per day with
/// a bar for each stretch of hours.
class AvailabilityScreen extends ConsumerStatefulWidget {
  const AvailabilityScreen({super.key});

  @override
  ConsumerState<AvailabilityScreen> createState() => _AvailabilityScreenState();
}

class _AvailabilityScreenState extends ConsumerState<AvailabilityScreen> {
  final _week = GlobalKey<_AvailabilityWeekState>();

  Future<void> _openTimeOffList() async {
    final day = await context.push<DateTime>(
      '${GoRouterState.of(context).matchedLocation}/time-off',
    );
    if (day != null) {
      ref.read(availabilityFocusProvider.notifier).show(day);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final session = switch (ref.watch(authControllerProvider)) {
      Authenticated(:final session) => session,
      _ => null,
    };
    final slots = session == null
        ? null
        : ref.watch(availabilityProvider(session.accountId));
    return EarlierLayouts.off(
      child: Scaffold(
        backgroundColor: ct.colors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubPageHeader(
              backLabel: l10n.navProfile,
              title: l10n.navAvailability,
              backTrailing: Semantics(
                button: true,
                label: l10n.timeOffListTooltip,
                excludeSemantics: true,
                child: InkWell(
                  key: const Key('time-off-list'),
                  onTap: _openTimeOffList,
                  child: Container(
                    constraints: BoxConstraints(minHeight: ct.sizes.tapTarget),
                    padding: EdgeInsets.symmetric(horizontal: sp.s),
                    alignment: Alignment.centerRight,
                    child: Text(
                      l10n.timeOffListTooltip,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ct.text.meta.copyWith(color: ct.colors.ink),
                    ),
                  ),
                ),
              ),
              actions: [
                HeaderIconButton(
                  key: const Key('availability-add'),
                  icon: Icons.add,
                  tooltip: l10n.availabilityAddMenu,
                  onPressed: slots?.hasValue ?? false
                      ? () => _week.currentState?.openAdd()
                      : null,
                ),
              ],
            ),
            Expanded(
              child: session == null || slots == null
                  ? const SizedBox()
                  : slots.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, _) => ClientErrorState(
                        text: availabilityErrorMessage(
                          error,
                          l10n,
                          loading: true,
                        ),
                        retryLabel: l10n.availabilityRetry,
                        onRetry: () => ref.invalidate(
                          availabilityProvider(session.accountId),
                        ),
                      ),
                      data: (slots) => AvailabilityWeek(
                        key: _week,
                        accountId: session.accountId,
                        slots: slots,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bar the trainer tapped: the slot on one day of the shown week.
typedef _Selection = ({AvailabilitySlot slot, DateTime day});

/// One week of availability with its navigation and the legend.
class AvailabilityWeek extends ConsumerStatefulWidget {
  const AvailabilityWeek({
    super.key,
    required this.accountId,
    required this.slots,
  });

  final String accountId;
  final List<AvailabilitySlot> slots;

  @override
  ConsumerState<AvailabilityWeek> createState() => _AvailabilityWeekState();
}

class _AvailabilityWeekState extends ConsumerState<AvailabilityWeek> {
  late DateTime _today;
  late DateTime _currentWeek;
  late DateTime _weekStart;
  _Selection? _selected;

  @override
  void initState() {
    super.initState();
    _today = ref.read(availabilityTodayProvider);
    _currentWeek = mondayOf(_today);
    _weekStart = _currentWeek;
  }

  @override
  void didUpdateWidget(AvailabilityWeek oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A reload may have split or removed the selected slot.
    if (_selected case (
      :final slot,
      day: _,
    ) when !widget.slots.any((other) => other.id == slot.id)) {
      _selected = null;
    }
  }

  void _focus(DateTime day) {
    final week = mondayOf(day);
    setState(() {
      _weekStart = week.isBefore(_currentWeek) ? _currentWeek : week;
      _selected = null;
    });
  }

  void _showWeek(int offset) {
    setState(() {
      _weekStart = _addDays(_weekStart, 7 * offset);
      _selected = null;
    });
  }

  void _toggle(AvailabilitySlot slot, DateTime day) {
    setState(() {
      final selected = _selected;
      _selected = selected != null && selected.slot.id == slot.id
          ? null
          : (slot: slot, day: day);
    });
  }

  AvailabilityController get _controller =>
      ref.read(availabilityProvider(widget.accountId).notifier);

  /// The "+" of the header: hours or time off.
  Future<void> openAdd() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _selected = null);
    final hours = await showAppSheet<bool>(
      context,
      builder: (context) => AppSheet(
        title: l10n.availabilityAddMenu,
        titleSmall: true,
        children: [
          SizedBox(height: context.ct.spacing.section),
          AppRow(
            key: const Key('availability-add-hours'),
            title: l10n.availabilityAddHoursOption,
            horizontalPadding: 0,
            onTap: () => Navigator.of(context).pop(true),
          ),
          AppRow(
            key: const Key('availability-add-time-off'),
            title: l10n.availabilityAddTimeOff,
            horizontalPadding: 0,
            bottomLine: true,
            onTap: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (!mounted || hours == null) return;
    if (hours) {
      await _openEditor(NewHours(weekStart: _weekStart));
    } else {
      await _openTimeOffEditor(
        NewTimeOff(day: _weekStart.isAfter(_today) ? _weekStart : _today),
      );
    }
  }

  Future<void> _openEditor(AvailabilityEditorTarget target) async {
    // The shell's snack bars would otherwise cover the sheet's lower buttons.
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final message = await showAppSheet<String>(
      context,
      builder: (_) => EarlierLayouts.off(
        child: ClientFormTheme(
          child: AvailabilityEditorSheet(
            accountId: widget.accountId,
            target: target,
            today: _today,
          ),
        ),
      ),
    );
    if (message != null) {
      if (mounted) {
        setState(() => _selected = null);
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _openTimeOffEditor(TimeOffEditorTarget target) async {
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final message = await showTimeOffEditor(
      context,
      accountId: widget.accountId,
      target: target,
      now: ref.read(availabilityNowProvider),
    );
    if (message != null) {
      if (mounted) {
        setState(() => _selected = null);
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _openTimeOff(TimeOff timeOff) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    setState(() => _selected = null);
    final action = await showAppSheet<TimeOffDetailsAction>(
      context,
      builder: (_) => EarlierLayouts.off(
        child: TimeOffDetailsSheet(
          timeOff: timeOff,
          now: ref.read(availabilityNowProvider),
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    switch (action) {
      case null:
        return;
      case TimeOffDetailsAction.edit:
        await _openTimeOffEditor(EditTimeOff(timeOff));
      case TimeOffDetailsAction.cancel:
        final confirmed = await showTimeOffCancelSheet(context, timeOff);
        if (confirmed != true) {
          return;
        }
        String message;
        try {
          await ref.read(timeOffApiProvider).cancel(timeOff.id);
          message = timeOff.status == TimeOffStatus.requested
              ? l10n.timeOffWithdrawn
              : l10n.timeOffCancelled;
        } catch (e) {
          message = timeOffErrorMessage(e, l10n);
        }
        ref.invalidate(ownTimeOffProvider(widget.accountId));
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _remove(_Selection selection) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final scope = await showAppSheet<_RemoveScope>(
      context,
      builder: (_) => _RemoveSheet(slot: selection.slot),
    );
    if (scope == null) {
      return;
    }
    final slot = selection.slot;
    String message;
    try {
      await _controller.change(
        (api) => api.remove(
          slot,
          onDate: scope == _RemoveScope.day && slot.isWeekly
              ? selection.day
              : null,
        ),
      );
      message = l10n.availabilityRemoved;
      if (mounted) {
        setState(() => _selected = null);
      }
    } catch (e) {
      message = availabilityErrorMessage(e, l10n);
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final weekEnd = _addDays(_weekStart, 6);
    ref.listen(availabilityFocusProvider, (_, day) {
      if (day != null) {
        _focus(day);
        ref.read(availabilityFocusProvider.notifier).clear();
      }
    });
    final nextWeek = _addDays(_weekStart, 7);
    final timeOff = [
      for (final entry
          in ref.watch(ownTimeOffProvider(widget.accountId)).value ??
              const <TimeOff>[])
        if (entry.isActive &&
            entry.startsAt.isBefore(nextWeek) &&
            entry.endsAt.isAfter(_weekStart))
          entry,
    ];
    final canGoBack = _weekStart.isAfter(_currentWeek);

    final week = Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: sp.m),
          child: Row(
            children: [
              IconButton(
                tooltip: l10n.availabilityPreviousWeek,
                onPressed: canGoBack ? () => _showWeek(-1) : null,
                icon: Icon(
                  Icons.chevron_left,
                  size: ct.sizes.icon,
                  color: canGoBack ? c.ink : c.faint,
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    weekRange(_weekStart),
                    key: const Key('availability-week'),
                    textAlign: TextAlign.center,
                    style: ct.text.rowTitle,
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.availabilityNextWeek,
                onPressed: () => _showWeek(1),
                icon: Icon(
                  Icons.chevron_right,
                  size: ct.sizes.icon,
                  color: c.ink,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(sp.xs, sp.xs, sp.m, 0),
            child: _WeekCalendar(
              weekStart: _weekStart,
              today: _today,
              slots: [
                for (final slot in widget.slots)
                  if (_appliesInWeek(slot, _weekStart, weekEnd)) slot,
              ],
              timeOff: timeOff,
              onTapTimeOff: _openTimeOff,
              selected: _selected,
              onTapSlot: _toggle,
              onTapOutside: () => setState(() => _selected = null),
              onRemove: _remove,
              onEdit: (selection) =>
                  _openEditor(EditHours(selection.slot, day: selection.day)),
            ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(sp.page, sp.m, sp.page, sp.m),
          decoration: BoxDecoration(border: Border(top: ct.hairline)),
          child: _Legend(
            approved: timeOff.any(
              (entry) => entry.status == TimeOffStatus.approved,
            ),
            requested: timeOff.any(
              (entry) => entry.status == TimeOffStatus.requested,
            ),
          ),
        ),
      ],
    );
    // On a short screen the whole page scrolls instead of squeezing the
    // hours.
    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          physics: box.maxHeight >= ct.availability.minWeekHeight
              ? const NeverScrollableScrollPhysics()
              : null,
          child: SizedBox(
            height: math.max(box.maxHeight, ct.availability.minWeekHeight),
            child: week,
          ),
        ),
      ),
    );
  }

  static bool _appliesInWeek(
    AvailabilitySlot slot,
    DateTime weekStart,
    DateTime weekEnd,
  ) {
    for (var day = weekStart; !day.isAfter(weekEnd); day = _addDays(day, 1)) {
      if (slot.appliesOn(day)) {
        return true;
      }
    }
    return false;
  }
}

/// The hour grid of one week. Days before today stay empty: past hours are
/// not loaded.
class _WeekCalendar extends StatelessWidget {
  const _WeekCalendar({
    required this.weekStart,
    required this.today,
    required this.slots,
    required this.timeOff,
    required this.onTapTimeOff,
    required this.selected,
    required this.onTapSlot,
    required this.onTapOutside,
    required this.onRemove,
    required this.onEdit,
  });

  final DateTime weekStart;
  final DateTime today;
  final List<AvailabilitySlot> slots;
  final List<TimeOff> timeOff;
  final void Function(TimeOff timeOff) onTapTimeOff;
  final _Selection? selected;
  final void Function(AvailabilitySlot slot, DateTime day) onTapSlot;
  final VoidCallback onTapOutside;
  final void Function(_Selection selection) onRemove;
  final void Function(_Selection selection) onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final a = ct.availability;
    final days = [for (var i = 0; i < 7; i++) _addDays(weekStart, i)];
    final selectedDay = selected?.day;
    final step = a.hourStep;
    final stepMinutes = step * 60;

    // Every [step] hours over the configured day, widened to fit earlier or
    // later hours.
    var firstHour = a.firstHour;
    var lastHour = a.lastHour;
    for (final slot in slots) {
      firstHour = math.min(firstHour, slot.start.hour ~/ step * step);
      lastHour = math.max(
        lastHour,
        ((_minutes(slot.end) + stepMinutes - 1) ~/ stepMinutes) * step,
      );
    }
    final rows = (lastHour - firstHour) ~/ step;

    Widget dimmed(int index, Widget child) {
      final dim =
          selectedDay != null && !DateUtils.isSameDay(selectedDay, days[index]);
      return AnimatedOpacity(
        duration: ct.motion.short,
        opacity: dim ? a.dimOpacity : 1,
        child: child,
      );
    }

    final header = Row(
      children: [
        SizedBox(width: a.axisWidth),
        for (final (index, day) in days.indexed)
          Expanded(
            child: dimmed(
              index,
              _DayHeader(
                day: day,
                past: day.isBefore(today),
                highlighted:
                    selectedDay != null &&
                    DateUtils.isSameDay(selectedDay, day),
              ),
            ),
          ),
      ],
    );

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTapOutside,
      child: Column(
        children: [
          header,
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final edge = a.edgePadding;
                final rowHeight = math.max(
                  a.minRowHeight,
                  (constraints.maxHeight - 2 * edge) / rows,
                );
                final gridHeight = rows * rowHeight;
                final totalHeight = gridHeight + 2 * edge;
                double yAt(int minutes) =>
                    edge + (minutes - firstHour * 60) / stepMinutes * rowHeight;
                double y(TimeOfDay time) => yAt(_minutes(time));
                final columnWidth = (constraints.maxWidth - a.axisWidth) / 7;
                final labelHeight = sp.l;

                final children = <Widget>[
                  // Hour lines and labels.
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _GridPainter(
                        left: a.axisWidth,
                        top: edge,
                        rowHeight: rowHeight,
                        rows: rows,
                        color: c.line,
                        width: ct.shape.hairline,
                        dash: a.gridDash,
                        gap: a.gridGap,
                      ),
                    ),
                  ),
                  for (var row = 0; row <= rows; row++)
                    Positioned(
                      left: 0,
                      width: a.axisWidth - sp.s,
                      top: edge + row * rowHeight - labelHeight / 2,
                      height: labelHeight,
                      child: Text(
                        '${firstHour + row * step}:00',
                        textAlign: TextAlign.right,
                        textScaler: TextScaler.noScaling,
                        style: ct.text.caption,
                      ),
                    ),
                ];

                for (final (index, day) in days.indexed) {
                  final left = a.axisWidth + index * columnWidth;
                  final centre = left + columnWidth / 2;
                  if (selectedDay != null &&
                      DateUtils.isSameDay(selectedDay, day)) {
                    children.add(
                      Positioned(
                        left: left,
                        width: columnWidth,
                        top: 0,
                        height: totalHeight,
                        child: ColoredBox(color: c.primarySoft),
                      ),
                    );
                  }
                  if (day.isBefore(today)) {
                    continue;
                  }
                  for (final slot in slots) {
                    if (!slot.appliesOn(day)) {
                      continue;
                    }
                    final top = y(slot.start);
                    final height = math.max(a.barMinHeight, y(slot.end) - top);
                    final isSelected =
                        selected != null &&
                        selected!.slot.id == slot.id &&
                        DateUtils.isSameDay(selectedDay, day);
                    children.add(
                      Positioned(
                        left: centre - a.barTapWidth / 2,
                        width: a.barTapWidth,
                        top: top - sp.xs,
                        height: height + 2 * sp.xs,
                        child: dimmed(
                          index,
                          _Bar(
                            key: Key(
                              'availability-bar-${slot.id}-${formatDate(day)}',
                            ),
                            slot: slot,
                            day: day,
                            selected: isSelected,
                            onTap: () => onTapSlot(slot, day),
                          ),
                        ),
                      ),
                    );
                  }
                }

                // Time off covers the hours under it: those hours do not
                // apply while the trainer is away.
                double clampedY(int minutes) =>
                    yAt(minutes).clamp(0, totalHeight);
                for (final (index, day) in days.indexed) {
                  if (day.isBefore(today)) {
                    continue;
                  }
                  final dayEnd = _addDays(day, 1);
                  for (final entry in timeOff) {
                    final from = entry.startsAt.isAfter(day)
                        ? entry.startsAt
                        : day;
                    final to = entry.endsAt.isBefore(dayEnd)
                        ? entry.endsAt
                        : dayEnd;
                    if (!from.isBefore(to)) {
                      continue;
                    }
                    final wholeDay = from == day && to == dayEnd;
                    final top = wholeDay
                        ? 0.0
                        : clampedY(from.difference(day).inMinutes);
                    final bottom = wholeDay
                        ? totalHeight
                        : clampedY(to.difference(day).inMinutes);
                    children.add(
                      Positioned(
                        left:
                            a.axisWidth + index * columnWidth + a.timeOffInset,
                        width: columnWidth - 2 * a.timeOffInset,
                        top: top,
                        height: math.max(a.timeOffMinHeight, bottom - top),
                        child: dimmed(
                          index,
                          GestureDetector(
                            key: Key('time-off-${entry.id}-${formatDate(day)}'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onTapTimeOff(entry),
                            child: Semantics(
                              button: true,
                              label: timeOffKindLabel(l10n, entry.kind),
                              child: CustomPaint(
                                painter: timeOffHatch(
                                  ct,
                                  requested:
                                      entry.status == TimeOffStatus.requested,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                }

                if (selected case final selection?) {
                  final index = selection.day.difference(weekStart).inDays;
                  final centre =
                      a.axisWidth + index * columnWidth + columnWidth / 2;
                  final top = y(selection.slot.start);
                  final bottom = y(selection.slot.end);
                  children.add(
                    Positioned(
                      left: (centre - a.tipWidth / 2).clamp(
                        0,
                        constraints.maxWidth - a.tipWidth,
                      ),
                      width: a.tipWidth,
                      top: math.max(0, top - ct.sizes.buttonSmallHeight),
                      child: Center(child: _TimeTip(slot: selection.slot)),
                    ),
                  );
                  final onLeft = index == 6;
                  final button = ct.sizes.tapTarget;
                  final actionsHeight = 2 * button + sp.xs;
                  children.add(
                    Positioned(
                      left: onLeft
                          ? centre - a.barWidth / 2 - a.actionGap - button
                          : centre + a.barWidth / 2 + a.actionGap,
                      top: ((top + bottom) / 2 - actionsHeight / 2).clamp(
                        0,
                        math.max(0, totalHeight - actionsHeight),
                      ),
                      child: _BarActions(
                        onRemove: () => onRemove(selection),
                        onEdit: () => onEdit(selection),
                      ),
                    ),
                  );
                }

                final grid = SizedBox(
                  height: totalHeight,
                  child: Stack(clipBehavior: Clip.none, children: children),
                );
                return SingleChildScrollView(
                  physics: totalHeight > constraints.maxHeight
                      ? null
                      : const NeverScrollableScrollPhysics(),
                  child: grid,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The hatching of a block of time off: orange while it waits for a
/// decision, grey once approved.
HatchPainter timeOffHatch(ClientTheme ct, {required bool requested}) {
  final c = ct.colors;
  final a = ct.availability;
  if (requested) {
    final pending = c.orange.withValues(alpha: a.pendingOpacity);
    return HatchPainter.of(ct, color: pending, fill: pending);
  }
  return HatchPainter.of(
    ct,
    color: c.timeOffHatch.withValues(alpha: a.timeOffOpacity),
  );
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.day,
    required this.past,
    required this.highlighted,
  });

  final DateTime day;
  final bool past;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    return Container(
      padding: EdgeInsets.only(top: ct.spacing.s, bottom: ct.spacing.xs),
      color: highlighted ? c.primarySoft : null,
      child: Column(
        children: [
          Text(
            l10n.availabilityWeekdayShort('${day.weekday}'),
            maxLines: 1,
            style: ct.text.rowTitle.copyWith(color: past ? c.faint : c.ink),
          ),
          Text(
            _shortDate.format(day),
            maxLines: 1,
            style: ct.text.caption.copyWith(color: past ? c.faint : c.muted),
          ),
        ],
      ),
    );
  }
}

/// A bar for one stretch of hours: full when it repeats every week, hatched
/// with an outline when it applies on a single day.
class _Bar extends StatelessWidget {
  const _Bar({
    super.key,
    required this.slot,
    required this.day,
    required this.selected,
    required this.onTap,
  });

  final AvailabilitySlot slot;
  final DateTime day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final a = ct.availability;
    final bar = SizedBox(
      width: a.barWidth,
      height: double.infinity,
      child: slot.isWeekly
          ? ColoredBox(color: c.availabilityBar)
          : CustomPaint(
              painter: HatchPainter.of(
                ct,
                color: c.availabilityBar,
                outline: c.availabilityBar,
              ),
            ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '${_capitalize(_dayFormat.format(day))}, ${_timeRange(slot)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Container(
            height: double.infinity,
            padding: EdgeInsets.all(ct.spacing.xxs),
            decoration: BoxDecoration(
              border: Border.all(
                color: selected ? c.ink : Colors.transparent,
                width: ct.shape.focusOutline,
              ),
            ),
            child: bar,
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter({
    required this.left,
    required this.top,
    required this.rowHeight,
    required this.rows,
    required this.color,
    required this.width,
    required this.dash,
    required this.gap,
  });

  final double left;
  final double top;
  final double rowHeight;
  final int rows;
  final Color color;
  final double width;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width;
    for (var row = 0; row <= rows; row++) {
      final y = top + row * rowHeight;
      for (var x = left; x < size.width; x += dash + gap) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + dash, size.width), y),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) =>
      oldDelegate.rowHeight != rowHeight ||
      oldDelegate.rows != rows ||
      oldDelegate.color != color ||
      oldDelegate.width != width ||
      oldDelegate.dash != dash ||
      oldDelegate.gap != gap;
}

/// The hours of the selected bar, above it.
class _TimeTip extends StatelessWidget {
  const _TimeTip({required this.slot});

  final AvailabilitySlot slot;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return ColoredBox(
      color: ct.colors.ink,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: ct.spacing.s,
          vertical: ct.spacing.xxs,
        ),
        child: Text(
          _timeRange(slot),
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: ct.text.caption.copyWith(color: ct.colors.background),
        ),
      ),
    );
  }
}

/// Delete and edit, next to the selected bar.
class _BarActions extends StatelessWidget {
  const _BarActions({required this.onRemove, required this.onEdit});

  final VoidCallback onRemove;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final size = ct.sizes.tapTarget;
    Widget action(
      String tooltip,
      IconData icon,
      Color color,
      VoidCallback onPressed,
    ) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: c.background,
          border: Border.fromBorderSide(ct.hairline),
        ),
        child: IconButton(
          tooltip: tooltip,
          iconSize: ct.sizes.icon,
          padding: EdgeInsets.zero,
          color: color,
          icon: Icon(icon),
          onPressed: onPressed,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: ct.spacing.xs,
      children: [
        action(
          l10n.availabilityRemove,
          Icons.delete_outline,
          c.orange,
          onRemove,
        ),
        action(l10n.availabilityEditHours, Icons.edit_outlined, c.ink, onEdit),
      ],
    );
  }
}

/// Explains the bars; time off is explained only in weeks that show some.
class _Legend extends StatelessWidget {
  const _Legend({required this.approved, required this.requested});

  final bool approved;
  final bool requested;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final a = ct.availability;
    Widget swatch(Widget child) =>
        SizedBox(width: a.swatchWidth, height: a.swatchHeight, child: child);
    Widget entry(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: ct.spacing.s - ct.spacing.xxs,
      children: [
        mark,
        Flexible(child: Text(label, style: ct.text.meta)),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: ct.spacing.l,
      runSpacing: ct.spacing.xs,
      children: [
        entry(
          swatch(ColoredBox(color: c.availabilityBar)),
          l10n.availabilityLegendWeekly,
        ),
        entry(
          swatch(
            CustomPaint(
              painter: HatchPainter.of(
                ct,
                color: c.availabilityBar,
                outline: c.availabilityBar,
              ),
            ),
          ),
          l10n.availabilityLegendThisWeek,
        ),
        if (approved)
          entry(
            swatch(CustomPaint(painter: timeOffHatch(ct, requested: false))),
            l10n.availabilityLegendTimeOff,
          ),
        if (requested)
          entry(
            swatch(CustomPaint(painter: timeOffHatch(ct, requested: true))),
            l10n.availabilityLegendTimeOffRequested,
          ),
      ],
    );
  }
}

enum _RemoveScope { day, everyWeek }

/// Asks whether to remove the hours on the tapped day only or every week.
class _RemoveSheet extends StatelessWidget {
  const _RemoveSheet({required this.slot});

  final AvailabilitySlot slot;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sp = context.ct.spacing;
    return AppSheet(
      title: l10n.availabilityRemoveTitle,
      titleSmall: true,
      showClose: false,
      children: [
        SizedBox(height: sp.section),
        AppButton(
          kind: AppButtonKind.destructive,
          expand: true,
          label: l10n.availabilityRemoveThisDay,
          onPressed: () => Navigator.of(context).pop(_RemoveScope.day),
        ),
        if (slot.isWeekly) ...[
          SizedBox(height: sp.s),
          AppButton(
            kind: AppButtonKind.destructive,
            expand: true,
            label: l10n.availabilityRemoveEveryWeekday('${slot.weekday}'),
            onPressed: () => Navigator.of(context).pop(_RemoveScope.everyWeek),
          ),
        ],
        SizedBox(height: sp.s),
        AppButton.ghost(
          expand: true,
          label: l10n.availabilityCancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// What the editor sheet works on.
sealed class AvailabilityEditorTarget {
  const AvailabilityEditorTarget();
}

/// New hours, added on the chosen days of [weekStart]'s week or every week.
class NewHours extends AvailabilityEditorTarget {
  const NewHours({required this.weekStart});

  final DateTime weekStart;
}

/// A tapped bar: the slot on [day].
class EditHours extends AvailabilityEditorTarget {
  const EditHours(this.slot, {required this.day});

  final AvailabilitySlot slot;
  final DateTime day;
}

/// Adds or changes hours. Pops with the confirmation to show.
class AvailabilityEditorSheet extends ConsumerStatefulWidget {
  const AvailabilityEditorSheet({
    super.key,
    required this.accountId,
    required this.target,
    required this.today,
  });

  final String accountId;
  final AvailabilityEditorTarget target;
  final DateTime today;

  @override
  ConsumerState<AvailabilityEditorSheet> createState() =>
      _AvailabilityEditorSheetState();
}

class _AvailabilityEditorSheetState
    extends ConsumerState<AvailabilityEditorSheet> {
  late bool _everyWeek;
  late Set<int> _weekdays;
  late TimeOfDay _start;
  late TimeOfDay _end;
  DateTime? _validTo;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    switch (widget.target) {
      case EditHours(:final slot, :final day):
        _everyWeek = slot.isWeekly;
        _weekdays = {day.weekday};
        _start = slot.start;
        _end = slot.end;
        _validTo = slot.isWeekly ? slot.validTo : null;
      case NewHours():
        _everyWeek = true;
        _weekdays = {};
        _start = const TimeOfDay(hour: 16, minute: 0);
        _end = const TimeOfDay(hour: 20, minute: 0);
    }
  }

  bool get _editing => widget.target is EditHours;

  /// Days of the shown week before today cannot get hours of their own.
  bool _canPick(int weekday) {
    if (_editing) {
      return false;
    }
    if (_everyWeek) {
      return true;
    }
    final weekStart = (widget.target as NewHours).weekStart;
    return !_addDays(weekStart, weekday - 1).isBefore(widget.today);
  }

  void _setEveryWeek(bool everyWeek) {
    setState(() {
      _everyWeek = everyWeek;
      if (!_editing) {
        _weekdays.removeWhere((weekday) => !_canPick(weekday));
      }
      _error = null;
    });
  }

  String _title(AppLocalizations l10n) => switch (widget.target) {
    EditHours() => l10n.availabilityEditHours,
    NewHours(:final weekStart) =>
      _everyWeek
          ? l10n.availabilityNewTitle
          : l10n.availabilityNewThisWeekTitle(weekRange(weekStart)),
  };

  Future<void> _save(AppLocalizations l10n) async {
    if (_weekdays.isEmpty) {
      setState(() => _error = l10n.availabilityPickDays);
      return;
    }
    if (_minutes(_end) <= _minutes(_start)) {
      setState(() => _error = l10n.availabilityEndBeforeStart);
      return;
    }
    final weekdays = _weekdays.toList()..sort();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(availabilityProvider(widget.accountId).notifier)
          .change(
            (api) => switch (widget.target) {
              NewHours() when _everyWeek => api.add(
                weekdays: weekdays,
                start: _start,
                end: _end,
                validTo: _validTo,
              ),
              NewHours(:final weekStart) => api.add(
                dates: [
                  for (final weekday in weekdays)
                    _addDays(weekStart, weekday - 1),
                ],
                start: _start,
                end: _end,
              ),
              // Every week on a single day makes it repeat; this week on
              // weekly hours changes only that day.
              EditHours(:final slot, :final day) => api.update(
                slot,
                start: _start,
                end: _end,
                onDate: slot.isWeekly && !_everyWeek ? day : null,
                changeValidTo: _everyWeek,
                validTo: _validTo,
              ),
            },
          );
      if (mounted) {
        Navigator.of(context).pop(l10n.availabilitySaved);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = availabilityErrorMessage(e, l10n);
        });
      }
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

  Future<void> _pickValidTo() async {
    final today = widget.today;
    final picked = await showDatePickerSheet(
      context,
      firstDate: today,
      lastDate: _addDays(today, 365),
      today: today,
      initial: _validTo == null || _validTo!.isBefore(today)
          ? today
          : _validTo!,
    );
    if (picked != null && mounted) {
      setState(() => _validTo = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    Widget label(String text) => Padding(
      padding: EdgeInsets.only(top: sp.l, bottom: sp.s),
      child: Text(text, style: ct.text.fieldLabelAbove),
    );

    return AppSheet(
      title: _title(l10n),
      footer: AppButton.primary(
        key: const Key('availability-save'),
        label: l10n.availabilitySave,
        loading: _busy,
        onPressed: _busy ? null : () => _save(l10n),
      ),
      children: [
        label(l10n.availabilityRepeat),
        IgnorePointer(
          ignoring: _busy,
          child: AppSegmented<bool>(
            segments: [
              AppSegment(true, l10n.availabilityEveryWeek),
              AppSegment(false, l10n.availabilityThisWeek),
            ],
            selected: _everyWeek,
            onChanged: _setEveryWeek,
          ),
        ),
        label(l10n.availabilityDays),
        Row(
          spacing: sp.xs,
          children: [
            for (var weekday = 1; weekday <= 7; weekday++)
              Expanded(
                child: _WeekdayToggle(
                  label: l10n.availabilityWeekdayShort('$weekday'),
                  selected: _weekdays.contains(weekday),
                  onTap: _busy || !_canPick(weekday)
                      ? null
                      : () => setState(() {
                          _error = null;
                          if (!_weekdays.remove(weekday)) {
                            _weekdays.add(weekday);
                          }
                        }),
                ),
              ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: sp.m,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  label(l10n.availabilityStart),
                  PickerField(
                    key: const Key('availability-start'),
                    title: formatPickerTime(_start),
                    onTap: _busy ? null : () => _pickTime(start: true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  label(l10n.availabilityEnd),
                  PickerField(
                    key: const Key('availability-end'),
                    title: formatPickerTime(_end),
                    onTap: _busy ? null : () => _pickTime(start: false),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_everyWeek) ...[
          label(l10n.availabilityValidTo),
          Row(
            children: [
              Expanded(
                child: PickerField(
                  key: const Key('availability-valid-to'),
                  title: _validTo == null
                      ? l10n.availabilityNoEndDate
                      : _longDate.format(_validTo!),
                  onTap: _busy ? null : _pickValidTo,
                ),
              ),
              if (_validTo != null && !_busy)
                HeaderIconButton(
                  icon: Icons.close,
                  tooltip: l10n.availabilityClearEndDate,
                  onPressed: () => setState(() => _validTo = null),
                ),
            ],
          ),
        ],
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

/// A square weekday toggle; the chosen days are filled.
class _WeekdayToggle extends StatelessWidget {
  const _WeekdayToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: ct.availability.weekdayToggle,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c.primary : null,
            border: Border.all(
              color: selected ? c.primary : c.line,
              width: ct.shape.hairline,
            ),
          ),
          child: FittedBox(
            child: Padding(
              padding: EdgeInsets.all(ct.spacing.xs),
              child: Text(
                label,
                style: ct.text.segment.copyWith(
                  color: selected
                      ? c.onPrimary
                      : enabled
                      ? c.ink
                      : c.faint,
                  fontWeight: selected ? ct.text.selectedWeight : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Monday of [day]'s week.
DateTime mondayOf(DateTime day) => _addDays(day, 1 - day.weekday);

/// The week as „2.11 – 8.11”.
String weekRange(DateTime weekStart) =>
    '${_shortDate.format(weekStart)} – ${_shortDate.format(_addDays(weekStart, 6))}';

String availabilityErrorMessage(
  Object error,
  AppLocalizations l10n, {
  bool loading = false,
}) {
  if (error is ApiException) {
    return switch (error.statusCode) {
      null => l10n.availabilityNetworkError,
      401 || 403 => l10n.availabilityAccessError,
      404 => l10n.availabilityNotFound,
      409 => l10n.availabilityOverlap,
      400 => l10n.availabilityValidationError,
      _ => loading ? l10n.availabilityLoadError : l10n.availabilitySaveError,
    };
  }
  return loading ? l10n.availabilityLoadError : l10n.availabilitySaveError;
}

// Calendar arithmetic on dates, safe across daylight saving changes.
DateTime _addDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

final _dayFormat = DateFormat('EEEE, d MMMM', 'pl');
final _shortDate = DateFormat('d.MM', 'pl');
final _longDate = DateFormat('d MMMM y', 'pl');

String _timeRange(AvailabilitySlot slot) =>
    '${formatTime(slot.start)}–${formatTime(slot.end)}';

int _minutes(TimeOfDay time) => time.hour * 60 + time.minute;

String _capitalize(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
