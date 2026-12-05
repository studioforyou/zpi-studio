import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/app/shell/client_shell.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/features/accounts/data/profile_view_preferences.dart';
import 'package:mobile/features/schedule/data/client_schedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';
import 'package:mobile/features/schedule/data/series_changes.dart';
import 'package:mobile/features/schedule/data/studio_trainers.dart';
import 'package:mobile/features/schedule/presentation/client/calendar_strip.dart';
import 'package:mobile/features/schedule/presentation/client/class_day_list.dart';
import 'package:mobile/features/schedule/presentation/calendar_sync_screen.dart';
import 'package:mobile/features/schedule/presentation/client/classes_bars.dart';
import 'package:mobile/features/schedule/presentation/client_schedule_filter.dart';
import 'package:mobile/features/schedule/presentation/widgets/add_to_calendar.dart';
import 'package:mobile/features/schedule/presentation/widgets/client_schedule_filters.dart';
import 'package:mobile/features/schedule/presentation/widgets/series_changes_banner.dart';
import 'package:mobile/features/trainings/data/group_classes_api.dart';
import 'package:mobile/features/trainings/data/personal_trainings_api.dart';
import 'package:mobile/features/trainings/presentation/personal_training_screen.dart';
import 'package:mobile/features/trainings/presentation/widgets/group_class_widgets.dart';
import 'package:mobile/features/trainings/presentation/group_class_details_screen.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Whose classes the Zajęcia tab shows.
enum ClassesMode { mine, all }

/// The Zajęcia tab: one calendar of the person's own classes and the
/// studio's whole offer (#281). It replaces Oferta and Mój grafik.
class ClientClassesScreen extends ConsumerWidget {
  const ClientClassesScreen({super.key, this.today, this.now});

  /// Fixed dates for tests; the device clock otherwise.
  final DateTime? today;
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(authControllerProvider);
    final session = clientSession(state);
    final scope = bookingScope(state);
    return Scaffold(
      appBar: ClientTabHeader(
        title: l10n.navClasses,
        actions: [
          HeaderIconButton(
            key: const Key('calendarSyncAction'),
            icon: Icons.sync_alt,
            tooltip: l10n.calendarSyncOpen,
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const CalendarSyncScreen()),
            ),
          ),
          HeaderIconButton(
            icon: Icons.history,
            tooltip: l10n.trainingHistoryTitle,
            onPressed: () => context.push(clientTrainingHistoryPath),
          ),
        ],
      ),
      body: scope == null || session == null
          ? ClassMessage(l10n.classesNoProfile)
          : _Classes(
              key: ValueKey(session.accountId),
              scope: scope,
              session: session,
              today: today,
              now: now,
            ),
    );
  }
}

class _Classes extends ConsumerStatefulWidget {
  const _Classes({
    super.key,
    required this.scope,
    required this.session,
    this.today,
    this.now,
  });

  final BookingScope scope;
  final Session session;
  final DateTime? today;
  final DateTime? now;

  @override
  ConsumerState<_Classes> createState() => _ClassesState();
}

/// How many weeks the day list shows at first.
const _initialWeeks = 2;

class _ClassesState extends ConsumerState<_Classes> {
  late final DateTime _today = _dateOnly(widget.today ?? DateTime.now());
  late DateTime _selected = _today;
  late DateTime _rangeStart = weekStart(_today);
  int _weeks = _initialWeeks;
  bool _expanded = false;
  ClassesMode _mode = ClassesMode.mine;

  /// Whose classes Moje shows, for a family account: a view filter only, the
  /// app keeps its active profile. At least one person stays on.
  late Set<String> _people = {widget.scope.profileId};
  ClientScheduleFilter _filter = const ClientScheduleFilter();

  final _listController = ScrollController();

  /// How far the month is open, 0 to 1, for the next-class bar to fold.
  final _calendarOpen = ValueNotifier<double>(0);
  final _dayKeys = <DateTime, GlobalKey>{};

  /// Set while the list scrolls to the selected day, so that the scroll
  /// does not pick another day.
  bool _scrollingToDay = false;

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  @override
  void didUpdateWidget(_Classes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope.profileId != widget.scope.profileId) {
      _people = {widget.scope.profileId};
    }
  }

  @override
  void dispose() {
    _listController.dispose();
    _calendarOpen.dispose();
    super.dispose();
  }

  bool get _showRelated =>
      ref
          .watch(
            profileViewPreferencesProvider((
              accountId: widget.scope.accountId,
              profileId: widget.scope.profileId,
            )),
          )
          .value ??
      false;

  bool get _hasFamily => _showRelated && widget.session.profiles.length > 1;

  List<String> get _familyIds => [
    for (final profile in widget.session.profiles) profile.id,
  ];

  /// Whether Moje shows [event]: in a family, only the people picked.
  bool _inView(ScheduleEvent event) =>
      _owner(event) == null || _people.contains(_owner(event)!.id);

  void _togglePerson(String? id) {
    setState(() {
      if (id == null) {
        _people = {..._familyIds};
      } else if (_people.contains(id)) {
        if (_people.length > 1) _people = {..._people}..remove(id);
      } else {
        _people = {..._people, id};
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  ScheduleWindow _week(DateTime start) => (from: start, to: addDays(start, 7));

  List<ScheduleWindow> get _listWeeks => [
    for (var i = 0; i < _weeks; i++) _week(addDays(_rangeStart, 7 * i)),
  ];

  /// The weeks of the month grid, for its markers.
  List<ScheduleWindow> get _monthWeeks {
    final first = DateTime(_selected.year, _selected.month);
    final last = DateTime(
      _selected.year,
      _selected.month,
      DateUtils.getDaysInMonth(_selected.year, _selected.month),
    );
    return [
      for (
        var start = weekStart(first);
        !start.isAfter(last);
        start = addDays(start, 7)
      )
        _week(start),
    ];
  }

  ProviderListenable<AsyncValue<List<ScheduleEvent>>> _mineFor(
    ScheduleWindow window,
  ) => _hasFamily
      ? familyScheduleProvider((
          accountId: widget.session.accountId,
          window: window,
        ))
      : clientScheduleProvider((
          scope: widget.scope,
          window: window,
          reservationsOnly: true,
        ));

  ProviderListenable<AsyncValue<List<ScheduleEvent>>> _allFor(
    ScheduleWindow window,
  ) => clientScheduleProvider((
    scope: widget.scope,
    window: window,
    reservationsOnly: false,
  ));

  /// The events of [windows] once they all load; the error or `null` while
  /// one is still loading.
  ({List<ScheduleEvent>? events, Object? error}) _load(
    List<ScheduleWindow> windows,
    ProviderListenable<AsyncValue<List<ScheduleEvent>>> Function(ScheduleWindow)
    provider,
  ) {
    // A class moved to another week comes in both weeks: once is enough.
    final events = <String, ScheduleEvent>{};
    Object? error;
    var loading = false;
    for (final window in windows) {
      final value = ref.watch(provider(window));
      if (value.hasError && !value.hasValue) {
        error ??= value.error;
      } else if (value.value case final list?) {
        for (final event in list) {
          events.putIfAbsent(event.id, () => event);
        }
      } else {
        loading = true;
      }
    }
    if (error != null) return (events: null, error: error);
    return (events: loading ? null : events.values.toList(), error: null);
  }

  Future<void> _refresh() async {
    if (!isCurrentBookingScope(ref, widget.scope)) return;
    final scopes = [
      if (_hasFamily)
        for (final id in _familyIds)
          (accountId: widget.session.accountId, profileId: id)
      else
        widget.scope,
    ];
    for (final window in {..._listWeeks, if (_expanded) ..._monthWeeks}) {
      for (final scope in scopes) {
        final query = (scope: scope, window: window);
        ref.invalidate(personalTrainingsProvider(query));
        ref.invalidate(classReservationsProvider(query));
        ref.invalidate(groupClassesProvider(query));
      }
      ref.invalidate(clientScheduleProvider);
      ref.invalidate(familyScheduleProvider);
    }
    ref.invalidate(scheduleChangesProvider(ParticipantChanges(widget.scope)));
  }

  void _select(DateTime day) {
    day = _dateOnly(day);
    setState(() {
      _selected = day;
      final end = addDays(_rangeStart, 7 * _weeks);
      if (day.isBefore(_rangeStart) || !day.isBefore(end)) {
        _rangeStart = weekStart(day);
        _weeks = _initialWeeks;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  /// Scrolls the list to the selected day, or to the next day with classes.
  Future<void> _scrollToSelected() async {
    if (!mounted) return;
    final days = _dayKeys.keys.toList()..sort();
    final target = days.where((day) => !day.isBefore(_selected)).firstOrNull;
    final context = target == null ? null : _dayKeys[target]?.currentContext;
    if (context == null || !_listController.hasClients) return;
    _scrollingToDay = true;
    await Scrollable.ensureVisible(
      context,
      duration: this.context.ct.motion.medium,
      curve: Curves.easeOutCubic,
    );
    _scrollingToDay = false;
  }

  /// After the person scrolls the list, the strip follows the day at the top.
  bool _onScrollEnd(ScrollEndNotification notification) {
    if (_scrollingToDay || notification.depth != 0) return false;
    final list = _listKey.currentContext?.findRenderObject();
    if (list is! RenderBox || !list.attached) return false;
    DateTime? top;
    final days = _dayKeys.keys.toList()..sort();
    for (final day in days) {
      final box = _dayKeys[day]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached) continue;
      final y = box.localToGlobal(Offset.zero, ancestor: list).dy;
      if (y <= 1) {
        top = day;
      } else {
        top ??= day;
        break;
      }
    }
    if (top != null && top != _selected) setState(() => _selected = top!);
    return false;
  }

  final _listKey = GlobalKey();

  /// Set while looking for the next week with classes.
  bool _searching = false;

  /// How many weeks ahead "Pokaż najbliższy tydzień z zajęciami" looks.
  static const _searchWeeks = 12;

  /// Loads the weeks after the list one by one and selects the first day
  /// with classes the list would show, so the calendar and the list move
  /// there.
  Future<void> _showNearestWeek() async {
    if (_searching) return;
    setState(() => _searching = true);
    final serviceTypes =
        ref.read(scheduleServiceTypesProvider).value ?? const {};
    final scope = widget.scope;
    DateTime? found;
    try {
      var start = addDays(_rangeStart, 7 * _weeks);
      for (var i = 0; i < _searchWeeks && found == null; i++) {
        final window = _week(start);
        final provider = _mode == ClassesMode.all
            ? clientScheduleProvider((
                scope: scope,
                window: window,
                reservationsOnly: false,
              )).future
            : _hasFamily
            ? familyScheduleProvider((
                accountId: widget.session.accountId,
                window: window,
              )).future
            : clientScheduleProvider((
                scope: scope,
                window: window,
                reservationsOnly: true,
              )).future;
        final subscription = ref.listenManual(provider, (_, _) {});
        try {
          final events = await subscription.read();
          if (!mounted) return;
          final shown = _mode == ClassesMode.mine
              ? events.where(_inView).toList()
              : events;
          found = _sections(context, shown, serviceTypes).firstOrNull?.day;
        } finally {
          subscription.close();
        }
        start = addDays(start, 7);
      }
    } catch (_) {
      // Shown below like an empty search.
    }
    if (!mounted) return;
    setState(() => _searching = false);
    if (found case final day?) {
      _select(day);
    } else {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).classesNoneAhead(_searchWeeks),
          ),
        ),
      );
    }
  }

  /// The account's profiles booked for each class in the list, by class id.
  Map<String, List<String>> _bookedBy = {};

  /// The names of the account's [profileIds], "Ja" for the active one.
  String _names(AppLocalizations l10n, List<String> profileIds) => [
    for (final profile in widget.session.profiles)
      if (profileIds.contains(profile.id))
        profile.id == widget.scope.profileId
            ? l10n.classesSelf
            : profile.displayName,
  ].join(', ');

  /// Whom the class sheet books by default: the first child for a class for
  /// children, the active profile otherwise.
  String _defaultPerson(GroupClass event) {
    final types = ref.read(scheduleServiceTypesProvider).value ?? const {};
    final kids = types[event.serviceTypeId]?.ageGroup == AgeGroup.children;
    final child = widget.session.profiles.where((p) => p.isChild).firstOrNull;
    return _hasFamily && kids && child != null
        ? child.id
        : widget.scope.profileId;
  }

  /// Whether the calendar already shows today: its week, and in the month
  /// view also its month.
  bool get _showsToday =>
      weekStart(_selected) == weekStart(_today) &&
      (!_expanded ||
          (_selected.year == _today.year && _selected.month == _today.month));

  /// Back to today: selects it, folds the month and scrolls the list there.
  void _goToToday() {
    setState(() => _expanded = false);
    _select(_today);
  }

  void _setMode(ClassesMode mode) {
    setState(() => _mode = mode);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  /// Opens the class sheet for [profileId] (the active profile by default)
  /// and tells it which of the account's profiles are [booked].
  Future<GroupClassSheetResult?> _openClass(
    String eventId, {
    String? profileId,
    List<String>? booked,
    bool fromChanges = false,
  }) async {
    if (!isCurrentBookingScope(ref, widget.scope)) return null;
    final result = await context.push<GroupClassSheetResult>(
      clientClassDetailsLocation(
        eventId,
        profileId: profileId == widget.scope.profileId ? null : profileId,
        booked: _hasFamily ? booked : null,
        fromChanges: fromChanges,
      ),
    );
    if (result == GroupClassSheetResult.browse && mounted) {
      _setMode(ClassesMode.all);
    }
    return result;
  }

  void _openPersonal(PersonalSession session, {Profile? owner}) {
    if (!isCurrentBookingScope(ref, widget.scope)) return;
    final scope = owner == null
        ? widget.scope
        : (accountId: widget.session.accountId, profileId: owner.id);
    showPersonalTrainingSheet(context, (
      scope: scope,
      reservationId: session.reservationId,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final sp = ct.spacing;
    final l10n = AppLocalizations.of(context);
    final serviceTypes =
        ref.watch(scheduleServiceTypesProvider).value ?? const {};
    final trainers = ref.watch(studioTrainersProvider).value ?? const [];

    final family = _load(_listWeeks, _mineFor);
    final mine = (
      events: family.events?.where(_inView).toList(),
      error: family.error,
    );
    final all = _mode == ClassesMode.all ? _load(_listWeeks, _allFor) : null;
    final markWeeks = _expanded ? _monthWeeks : _listWeeks;
    final marked = (_load(markWeeks, _mineFor).events ?? family.events ?? [])
        .where(_inView)
        .toList();
    final shown = _mode == ClassesMode.mine ? mine : all!;
    // In Wszystkie the person filter does not apply: a class booked for
    // anyone of the account counts as one's own.
    _bookedBy = {};
    for (final event in family.events ?? const <ScheduleEvent>[]) {
      final id = _unwrap(event).id;
      (_bookedBy[id] ??= []).add(_owner(event)?.id ?? widget.scope.profileId);
    }

    final filterBar = ClientScheduleFilterBar(
      filter: _filter,
      events: [
        for (final event in (all?.events ?? mine.events ?? const []))
          if (_unwrap(event) case final ClientScheduleEvent e) e.groupClass,
      ],
      serviceTypes: serviceTypes,
      trainers: trainers,
      onChanged: (filter) {
        if (mounted) setState(() => _filter = filter);
      },
    );

    final next = _nextClass(mine.events ?? const []);

    return Column(
      children: [
        CalendarStrip(
          selected: _selected,
          today: _today,
          expanded: _expanded,
          marks: _marks(marked),
          onSelect: _select,
          onExpandedChanged: (value) => setState(() => _expanded = value),
          progress: _calendarOpen,
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(sp.page, 0, sp.s, sp.m),
          child: Row(
            children: [
              Expanded(
                child: AppSegmented<ClassesMode>(
                  segments: [
                    AppSegment(ClassesMode.mine, l10n.classesMine),
                    AppSegment(ClassesMode.all, l10n.classesAll),
                  ],
                  selected: _mode,
                  onChanged: _setMode,
                ),
              ),
              HeaderIconButton(
                key: const Key('classes-today'),
                icon: Icons.today_outlined,
                tooltip: l10n.classesBackToToday,
                onPressed: _showsToday ? null : _goToToday,
              ),
              HeaderIconButton(
                icon: Icons.filter_list,
                tooltip: _filter.activeCount == 0
                    ? l10n.scheduleFilters
                    : l10n.scheduleFiltersActive(_filter.activeCount),
                badge: _filter.activeCount,
                onPressed: () => filterBar.open(context),
              ),
            ],
          ),
        ),
        if (_hasFamily)
          // In Wszystkie the person filter slides up under Moje / Wszystkie.
          ClipRect(
            child: AnimatedAlign(
              alignment: Alignment.bottomCenter,
              heightFactor: _mode == ClassesMode.mine ? 1 : 0,
              duration: ct.motion.medium,
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: _mode == ClassesMode.mine ? 1 : 0,
                duration: ct.motion.medium,
                curve: Curves.easeOut,
                child: IgnorePointer(
                  ignoring: _mode != ClassesMode.mine,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(sp.page, 0, sp.page, sp.m),
                    child: PersonFilter<String?>(
                      choices: [
                        for (final profile in widget.session.profiles)
                          PersonChoice(
                            value: profile.id,
                            label: profile.isChild
                                ? profile.displayName
                                : l10n.classesSelf,
                          ),
                        PersonChoice(
                          value: null,
                          label: l10n.scheduleAllProfiles,
                          everyone: true,
                        ),
                      ],
                      selected: _people,
                      onChanged: _togglePerson,
                    ),
                  ),
                ),
              ),
            ),
          ),
        _ChangesStrip(
          owner: ParticipantChanges(widget.scope),
          onOpen: (eventId) => _openClass(
            eventId,
            booked: _bookedBy[eventId],
            fromChanges: true,
          ),
        ),
        if (next != null)
          // The next-class bar folds away while the month opens.
          ValueListenableBuilder<double>(
            valueListenable: _calendarOpen,
            child: next,
            builder: (_, open, child) => open >= 1
                ? const SizedBox.shrink()
                : ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: 1 - open,
                      child: child,
                    ),
                  ),
          ),
        Expanded(
          child: KeyedSubtree(
            key: _listKey,
            child: _list(context, shown, serviceTypes),
          ),
        ),
      ],
    );
  }

  Widget _list(
    BuildContext context,
    ({List<ScheduleEvent>? events, Object? error}) shown,
    Map<String, ScheduleServiceType> serviceTypes,
  ) {
    final l10n = AppLocalizations.of(context);
    if (shown.error != null) {
      return ClassesLoadError(onRetry: _refresh);
    }
    final events = shown.events;
    if (events == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final sections = _sections(context, events, serviceTypes);
    _dayKeys.removeWhere(
      (day, _) => !sections.any((section) => section.day == day),
    );
    final empty = sections.isEmpty;
    return NotificationListener<ScrollEndNotification>(
      onNotification: _onScrollEnd,
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          controller: _listController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (empty)
              // In the middle of the list area, with a way to the next
              // classes right under the note.
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyWeeks(
                  text: _mode == ClassesMode.mine
                      ? l10n.classesMineEmpty
                      : _filter.activeCount > 0
                      ? l10n.classesFilteredEmpty
                      : l10n.classesAllEmpty,
                  searching: _searching,
                  onNext: _showNearestWeek,
                ),
              ),
            for (final section in sections)
              SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: KeyedSubtree(
                      key: _dayKeys.putIfAbsent(section.day, GlobalKey.new),
                      child: DayHeader(
                        day: section.day,
                        today: _today,
                        count: section.count,
                      ),
                    ),
                  ),
                  SliverList.list(
                    children: [
                      for (final (i, entry) in section.entries.indexed)
                        ClassEntryRow(
                          key: ValueKey(entry.key),
                          entry: entry,
                          showStart:
                              i == 0 ||
                              section.entries[i - 1].startsAt != entry.startsAt,
                        ),
                    ],
                  ),
                ],
              ),
            if (!empty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: context.ct.spacing.l),
                  child: Center(
                    child: AppButton.ghost(
                      label: l10n.classesShowNextWeek,
                      onPressed: () => setState(() => _weeks++),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static ScheduleEvent _unwrap(ScheduleEvent event) =>
      event is ProfileScheduleEvent ? event.event : event;

  static Profile? _owner(ScheduleEvent event) =>
      event is ProfileScheduleEvent ? event.profile : null;

  Map<DateTime, DayMarks> _marks(List<ScheduleEvent> events) {
    final marks = <DateTime, DayMarks>{};
    for (final source in events) {
      final event = _unwrap(source);
      if (event.status == EventStatus.cancelled) continue;
      final day = _dateOnly(event.startsAt);
      final before = marks[day];
      marks[day] = DayMarks(
        own: true,
        change: (before?.change ?? false) || event.seriesChange != null,
      );
    }
    return marks;
  }

  /// The person's next class, as the bar above the list.
  Widget? _nextClass(List<ScheduleEvent> events) {
    final now = _now;
    final next = events
        .where(
          (e) =>
              _unwrap(e).status != EventStatus.cancelled &&
              e.startsAt.isAfter(now),
        )
        .firstOrNull;
    if (next == null) return null;
    final l10n = AppLocalizations.of(context);
    final event = _unwrap(next);
    final time = DateFormat('HH:mm').format(event.startsAt);
    final day = _dateOnly(event.startsAt);
    final minutes = event.startsAt.difference(now).inMinutes;
    final when = [
      if (day == _dateOnly(now))
        l10n.classesNextToday(time)
      else if (day == addDays(_dateOnly(now), 1))
        l10n.classesNextTomorrow(time)
      else
        DateFormat('EEE d.MM HH:mm', 'pl').format(event.startsAt),
      if (minutes < 60) l10n.classesStartsIn(minutes < 1 ? 1 : minutes),
    ].join(' · ');
    return NextClassBar(
      when: when,
      title: _title(l10n, event),
      onTap: () => event is PersonalSession
          ? _openPersonal(event, owner: _owner(next))
          : _openClass(
              event.id,
              profileId: _owner(next)?.id,
              booked: _bookedBy[event.id],
            ),
    );
  }

  String _title(AppLocalizations l10n, ScheduleEvent event) =>
      event is PersonalSession
      ? (event.title ?? event.serviceTypeName ?? l10n.personalTitle)
      : (event is ClientScheduleEvent
                ? event.groupClass.name
                : event.title ?? event.serviceTypeName) ??
            l10n.classesTitle;

  List<DaySection> _sections(
    BuildContext context,
    List<ScheduleEvent> events,
    Map<String, ScheduleServiceType> serviceTypes,
  ) {
    final l10n = AppLocalizations.of(context);
    final c = context.ct.colors;
    final byDay = <DateTime, List<ClassEntry>>{};
    for (final source in events) {
      final event = _unwrap(source);
      final owner = _owner(source);
      ClassEntry? entry;
      if (event is ClientScheduleEvent) {
        if (!_filter.matches(event.groupClass, serviceTypes)) continue;
        entry = _classEntry(l10n, c, event.groupClass, source.id, owner);
      } else if (event is PersonalSession) {
        if (_mode == ClassesMode.all) continue;
        entry = _personalEntry(l10n, c, event, source.id, owner);
      }
      if (entry == null) continue;
      byDay.putIfAbsent(_dateOnly(event.startsAt), () => []).add(entry);
    }
    final days = byDay.keys.toList()..sort();
    return [
      for (final day in days)
        DaySection(
          day: day,
          entries: byDay[day]!
            ..sort((a, b) => a.startsAt.compareTo(b.startsAt)),
          count: _mode == ClassesMode.all ? byDay[day]!.length : null,
        ),
    ];
  }

  static String _leads(List<EventStaff> staff) => [
    for (final person in staff)
      if (person.isLead && person.displayName != null) person.displayName!,
  ].join(', ');

  String? _change(AppLocalizations l10n, GroupClass event) {
    final change = event.seriesChange;
    if (change == null || event.status == 'CANCELLED') return null;
    if (change.usualStartsAt case final usual?) {
      final sameDay = _dateOnly(usual) == _dateOnly(event.startsAt);
      return l10n.classesChangeTime(
        DateFormat(sameDay ? 'HH:mm' : 'EEE d.MM HH:mm', 'pl').format(usual),
      );
    }
    if (change.usualInstructors case final names? when names.isNotEmpty) {
      return l10n.classesChangeSubstitution(names.join(', '));
    }
    if (change.usualRooms case final rooms? when rooms.isNotEmpty) {
      return l10n.classesChangeRoom(rooms.join(', '));
    }
    return null;
  }

  ClassEntry _classEntry(
    AppLocalizations l10n,
    ClientPalette c,
    GroupClass event,
    String key,
    Profile? owner,
  ) {
    final cancelled = event.status == 'CANCELLED';
    final booked = _mode == ClassesMode.all ? _bookedBy[event.id] : null;
    final reserved = event.isReserved || booked != null;
    final own = reserved || event.isWaitlisted;
    final waiting = classWaitingEntry(event, now: _now);
    final minutes = event.startsAt.difference(_now).inMinutes;
    final soon =
        event.isReserved &&
        !cancelled &&
        minutes >= 0 &&
        minutes < 60 &&
        _dateOnly(event.startsAt) == _dateOnly(_now);
    final staff = _leads(event.staff);
    return ClassEntry(
      key: key,
      startsAt: event.startsAt,
      endsAt: event.endsAt,
      title: event.name ?? l10n.classesTitle,
      color: classColor(event.calendarColor, c),
      lines: cancelled
          ? [l10n.classesCancelledLine]
          : [
              if (staff.isNotEmpty) staff,
              if (event.roomNames.isNotEmpty) event.roomNames.join(', '),
            ],
      change: _change(l10n, event),
      label: _mode == ClassesMode.all && reserved ? l10n.classesReserved : null,
      aside: cancelled
          ? null
          : waiting?.position != null
          ? TextAside(l10n.classesWaitlistPositionShort(waiting!.position!))
          : soon
          ? TextAside(l10n.classesStartsIn(minutes < 1 ? 1 : minutes))
          : _mode == ClassesMode.all &&
                !reserved &&
                event.availablePlaces != null
          ? PlacesAside(event.availablePlaces!)
          : null,
      participant:
          owner?.displayName ??
          (_hasFamily && booked != null ? _names(l10n, booked) : null),
      dimmed: _mode == ClassesMode.all && !own,
      cancelled: cancelled,
      onTap: () => _openClass(
        event.id,
        profileId: owner?.id ?? _defaultPerson(event),
        booked: _bookedBy[event.id],
      ),
      onLongPress: own && !cancelled
          ? () => showAddToCalendarSheet(
              context,
              ref,
              ClientScheduleEvent(event),
              participant: _childFirstName(owner),
            )
          : null,
    );
  }

  ClassEntry _personalEntry(
    AppLocalizations l10n,
    ClientPalette c,
    PersonalSession event,
    String key,
    Profile? owner,
  ) {
    final cancelled = event.status == EventStatus.cancelled;
    final staff = _leads(event.staff);
    return ClassEntry(
      key: key,
      startsAt: event.startsAt,
      endsAt: event.endsAt,
      title: _title(l10n, event),
      color: c.muted,
      lines: [
        if (staff.isNotEmpty) staff,
        if (event.roomNames.isNotEmpty) event.roomNames.join(', '),
      ],
      participant: owner?.displayName,
      cancelled: cancelled,
      onTap: () => _openPersonal(event, owner: owner),
      onLongPress: cancelled
          ? null
          : () => showAddToCalendarSheet(
              context,
              ref,
              event,
              participant: _childFirstName(owner),
            ),
    );
  }

  /// A guardian's calendar entry names the child, e.g. "Zosia: Pole dance".
  String? _childFirstName(Profile? owner) {
    final profile =
        owner ??
        widget.session.profiles
            .where((p) => p.id == widget.scope.profileId)
            .firstOrNull;
    return profile != null && profile.isChild
        ? profile.displayName.split(' ').first
        : null;
  }
}

/// The open notices about changes in the person's classes, as an info strip
/// that opens their list.
class _ChangesStrip extends ConsumerWidget {
  const _ChangesStrip({required this.owner, required this.onOpen});

  final ChangesOwner owner;

  /// Opens a class over the list; its result says whether to close the list.
  final Future<GroupClassSheetResult?> Function(String eventId) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notices =
        ref.watch(scheduleChangesProvider(owner)).value ??
        const <ScheduleChangeNotice>[];
    if (notices.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: context.ct.spacing.m),
      child: InfoStrip(
        topGap: false,
        text: l10n.changeBannerTitle(notices.length),
        actionLabel: l10n.changeBannerShow,
        onAction: () => showAppSheet<void>(
          context,
          // The class opens over the list: its back arrow comes back here,
          // its close button closes both.
          builder: (sheetContext) => ScheduleChangesSheet(
            owner: owner,
            onOpen: (eventId) async {
              final result = await onOpen(eventId);
              if (result != null && sheetContext.mounted) {
                Navigator.of(sheetContext).pop();
              }
            },
          ),
        ),
      ),
    );
  }
}

/// No classes in the list: an icon, the note and a button to the nearest
/// week with classes, in the middle of the list area.
class _EmptyWeeks extends StatelessWidget {
  const _EmptyWeeks({
    required this.text,
    required this.searching,
    required this.onNext,
  });

  final String text;
  final bool searching;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: ct.spacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.event_outlined,
              size: ct.sizes.emptyIcon,
              color: Theme.of(context).colorScheme.primary,
            ),
            SizedBox(height: ct.spacing.m),
            Text(text, textAlign: TextAlign.center, style: ct.text.body),
            SizedBox(height: ct.spacing.m),
            AppButton.ghost(
              label: l10n.classesShowNearestWeek,
              loading: searching,
              onPressed: onNext,
            ),
          ],
        ),
      ),
    );
  }
}
