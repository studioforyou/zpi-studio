import 'package:flutter/material.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';
import 'package:mobile/features/schedule/presentation/event_kind_label.dart';
import 'package:mobile/features/schedule/presentation/service_type_filter_labels.dart';
import 'package:mobile/features/schedule/presentation/trainer_schedule_filter.dart';
import 'package:mobile/features/schedule/presentation/widgets/schedule_filter_sheet.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Kinds a trainer can filter by; blocks are not part of a trainer's
/// schedule.
const _kinds = [
  EventKind.groupClass,
  EventKind.personalTraining,
  EventKind.workshop,
  EventKind.consultation,
];

/// The filters of the trainer's Grafik, opened from its header.
class TrainerScheduleFilters {
  const TrainerScheduleFilters({
    required this.filter,
    required this.rooms,
    required this.onChanged,
    this.levels = const [],
    this.ageGroups = const [],
  });

  final TrainerScheduleFilter filter;

  /// Rooms of the loaded events, offered as filters.
  final List<String> rooms;
  final ValueChanged<TrainerScheduleFilter> onChanged;

  /// Service levels of the loaded events and the selected ones, from the
  /// easiest.
  final List<String> levels;

  /// Age groups of the loaded events and the selected ones.
  final List<AgeGroup> ageGroups;

  /// Opens the filter sheet.
  Future<void> open(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(
        initial: filter,
        // A selected room stays on the list after moving to a period
        // without it, so it can still be turned off.
        rooms: {...rooms, ...filter.rooms}.toList()..sort(),
        levels: levels,
        ageGroups: ageGroups,
        onChanged: onChanged,
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.initial,
    required this.rooms,
    required this.levels,
    required this.ageGroups,
    required this.onChanged,
  });

  final TrainerScheduleFilter initial;
  final List<String> rooms;
  final List<String> levels;
  final List<AgeGroup> ageGroups;
  final ValueChanged<TrainerScheduleFilter> onChanged;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late TrainerScheduleFilter _filter = widget.initial;

  /// Applies every change at once, so the calendar behind the sheet follows.
  void _update(TrainerScheduleFilter filter) {
    setState(() => _filter = filter);
    widget.onChanged(filter);
  }

  /// [values] with [value] added or taken out.
  static Set<T> _toggled<T>(Set<T> values, T value, bool on) =>
      on ? {...values, value} : ({...values}..remove(value));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    return ScheduleFilterSheet(
      onClear: () => _update(const TrainerScheduleFilter()),
      children: [
        SectionLabel(l10n.scheduleFilterKind),
        for (final kind in _kinds)
          AppCheckRow(
            value: _filter.kinds.contains(kind),
            title: eventKindLabel(l10n, kind),
            onChanged: (on) => _update(
              _filter.copyWith(kinds: _toggled(_filter.kinds, kind, on)),
            ),
          ),
        SectionLabel(l10n.scheduleFilterRole),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: sp.page),
          child: ChoiceOptions<TrainerRoleFilter>(
            options: [
              ChoiceOption(
                value: TrainerRoleFilter.any,
                title: l10n.scheduleFilterRoleAny,
              ),
              ChoiceOption(
                value: TrainerRoleFilter.lead,
                title: l10n.scheduleFilterRoleLead,
              ),
              ChoiceOption(
                value: TrainerRoleFilter.assistant,
                title: l10n.scheduleFilterRoleAssistant,
              ),
            ],
            selected: _filter.role,
            onChanged: (role) => _update(_filter.copyWith(role: role)),
          ),
        ),
        SectionLabel(l10n.scheduleFilterRoom),
        if (widget.rooms.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: sp.page),
            child: Text(l10n.scheduleFilterNoRooms, style: ct.text.meta),
          )
        else
          for (final room in widget.rooms)
            AppCheckRow(
              value: _filter.rooms.contains(room),
              title: room,
              onChanged: (on) => _update(
                _filter.copyWith(rooms: _toggled(_filter.rooms, room, on)),
              ),
            ),
        if (widget.levels.isNotEmpty) ...[
          SectionLabel(l10n.scheduleFilterLevel),
          for (final level in widget.levels)
            AppCheckRow(
              value: _filter.levels.contains(level),
              title: serviceLevelLabel(l10n, level),
              onChanged: (on) => _update(
                _filter.copyWith(levels: _toggled(_filter.levels, level, on)),
              ),
            ),
        ],
        if (widget.ageGroups.isNotEmpty) ...[
          SectionLabel(l10n.scheduleFilterAgeGroup),
          for (final group in widget.ageGroups)
            AppCheckRow(
              value: _filter.ageGroups.contains(group),
              title: ageGroupLabel(l10n, group),
              onChanged: (on) => _update(
                _filter.copyWith(
                  ageGroups: _toggled(_filter.ageGroups, group, on),
                ),
              ),
            ),
        ],
        SizedBox(height: sp.l),
        DecoratedBox(
          decoration: BoxDecoration(border: Border(top: ct.hairline)),
          child: ScheduleFilterSwitchRow(
            title: l10n.scheduleFilterShowCancelled,
            value: _filter.showCancelled,
            onChanged: (value) =>
                _update(_filter.copyWith(showCancelled: value)),
          ),
        ),
      ],
    );
  }
}
