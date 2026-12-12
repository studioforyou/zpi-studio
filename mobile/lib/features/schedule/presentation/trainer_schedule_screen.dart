import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/app/shell/client_shell.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';
import 'package:mobile/features/schedule/data/series_changes.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/schedule/presentation/calendar_sync_screen.dart';
import 'package:mobile/features/schedule/presentation/client/calendar_strip.dart';
import 'package:mobile/features/schedule/presentation/client/class_day_list.dart';
import 'package:mobile/features/schedule/presentation/client/classes_bars.dart';
import 'package:mobile/features/schedule/presentation/service_type_filter_labels.dart';
import 'package:mobile/features/schedule/presentation/substitution_offer_sheet.dart';
import 'package:mobile/features/schedule/presentation/trainer_schedule_filter.dart';
import 'package:mobile/features/schedule/presentation/widgets/add_to_calendar.dart';
import 'package:mobile/features/schedule/presentation/widgets/plan_form.dart';
import 'package:mobile/features/schedule/presentation/widgets/series_changes_banner.dart';
import 'package:mobile/features/schedule/presentation/widgets/trainer_schedule_filters.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/trainer_class_sheet.dart';
import 'package:mobile/features/trainings/presentation/widgets/group_class_widgets.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_overview_widgets.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// The trainer's Grafik (#281): the week strip that opens into the month over
/// one list of the trainer's classes, trainings and consultations, with the
/// substitutions they look for or can take over.
class TrainerScheduleScreen extends ConsumerWidget {
  const TrainerScheduleScreen({
    super.key,
    this.today,
    this.now,
    this.day,
    this.offerId,
    this.eventId,
  });

  /// Fixed dates for tests; the device clock otherwise.
  final DateTime? today;
  final DateTime? now;

  /// The day to show instead of today, from a link or a notification.
  final DateTime? day;

  /// A substitution offer to open over the schedule, on its day.
  final String? offerId;

  /// An event to open over the schedule, on its day.
  final String? eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = trainerOverviewScope(ref.watch(authControllerProvider));
    return scope == null
        ? Scaffold(
            appBar: ClientTabHeader(
              title: AppLocalizations.of(context).navSchedule,
            ),
          )
        : _Schedule(
            key: ValueKey(scope),
            scope: scope,
            today: today,
            now: now,
            day: day,
            offerId: offerId,
            eventId: eventId,
          );
  }
}

class _Schedule extends ConsumerStatefulWidget {
  const _Schedule({
    super.key,
    required this.scope,
    this.today,
    this.now,
    this.day,
    this.offerId,
    this.eventId,
  });

  final TrainerOverviewScope scope;
  final DateTime? today;
  final DateTime? now;
  final DateTime? day;
  final String? offerId;
  final String? eventId;

  @override
  ConsumerState<_Schedule> createState() => _ScheduleState();
}

/// How many weeks the list shows at first.
const _initialWeeks = 2;

/// One row of the list and what the calendar marks for it.
typedef _Row = ({DateTime day, ClassEntry entry, bool own, bool substitution});

class _ScheduleState extends ConsumerState<_Schedule>
    with WidgetsBindingObserver {
  late final DateTime _today = _dateOnly(widget.today ?? DateTime.now());
  late DateTime _selected = widget.day == null
      ? _today
      : _dateOnly(widget.day!);
  late DateTime _rangeStart = weekStart(_selected);
  int _weeks = _initialWeeks;
  bool _expanded = false;

  /// Kept while the app runs; filters start empty after a restart.
  TrainerScheduleFilter _filter = const TrainerScheduleFilter();

  final _listController = ScrollController();
  final _listKey = GlobalKey();

  /// How far the month is open, 0 to 1, for the next bar to fold.
  final _calendarOpen = ValueNotifier<double>(0);
  final _dayKeys = <DateTime, GlobalKey>{};

  /// Set while the list scrolls to the selected day, so that the scroll does
  /// not pick another day.
  bool _scrollingToDay = false;

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  DateTime get _now => widget.now ?? DateTime.now();

  String? get _staffId => widget.scope.staffId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToSelected();
      _openLinked();
    });
  }

  @override
  void didUpdateWidget(covariant _Schedule oldWidget) {
    super.didUpdateWidget(oldWidget);
    final linked =
        widget.day != oldWidget.day ||
        widget.offerId != oldWidget.offerId ||
        widget.eventId != oldWidget.eventId;
    if (!linked) return;
    if (widget.day case final day?) _select(day);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openLinked());
  }

  /// Opens the offer or the event of a link or a notification on its day.
  Future<void> _openLinked() async {
    final offerId = widget.offerId;
    final eventId = widget.eventId;
    final day = widget.day;
    if (!mounted || (offerId == null && eventId == null && day == null)) {
      return;
    }
    // The link is used once: the tab opens on today when the trainer comes
    // back to it, and the same notification can open it again.
    GoRouter.maybeOf(context)?.go(trainerSchedulePath);
    if (offerId == null && eventId == null) return;
    if (offerId != null) {
      // The same read as the sheet's: kept while the day is looked up.
      final offer = substitutionOfferProvider((
        scope: widget.scope,
        id: offerId,
      ));
      final keep = ref.listenManual(offer, (_, _) {});
      try {
        try {
          final startsAt = (await ref.read(offer.future)).startsAt;
          if (mounted && day == null) _select(startsAt);
        } catch (_) {
          // The sheet shows the error and a retry.
        }
        if (!mounted) return;
        await showSubstitutionOfferSheet(
          context,
          scope: widget.scope,
          id: offerId,
        );
      } finally {
        if (mounted) keep.close();
      }
      return;
    }
    // The same read as the class sheet's, kept until the sheet is open.
    final provider = ownScheduleEventProvider((
      accountId: widget.scope.accountId,
      eventId: eventId!,
    ));
    final keep = ref.listenManual(provider, (_, _) {});
    try {
      final ScheduleEvent event;
      try {
        event = await ref.read(provider.future);
      } catch (_) {
        // No longer the trainer's: the schedule of the day is enough.
        return;
      }
      if (!mounted) return;
      if (day == null) _select(event.startsAt);
      if (event.kind == EventKind.personalTraining) {
        // The booked training opens with its trainee and pass.
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        try {
          final events = await ref.read(
            trainerScheduleEventsProvider(
              _query(_week(weekStart(_dateOnly(event.startsAt)))),
            ).future,
          );
          final training = events
              .whereType<TraineeTraining>()
              .where((training) => training.eventId == event.id)
              .firstOrNull;
          if (!mounted) return;
          if (training != null) {
            _openTraining(training);
            return;
          }
        } catch (_) {
          if (!mounted) return;
        }
      }
      await showTrainerClassSheet(context, eventId: event.id);
    } finally {
      if (mounted) keep.close();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _listController.dispose();
    _calendarOpen.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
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

  PersonalTrainingsQuery _query(ScheduleWindow window) =>
      (scope: widget.scope, window: window);

  OfferQuery _offers(ScheduleWindow window, {required bool mine}) =>
      (scope: widget.scope, mine: mine, from: window.from, to: window.to);

  /// The events, the trainer's substitution requests and the offers of
  /// [windows]. Events are `null` while a week still loads; requests and
  /// offers that fail to load leave their lines out.
  ({
    List<ScheduleEvent>? events,
    Object? error,
    List<SubstitutionRequest> requests,
    List<SubstitutionOffer> offers,
    List<SubstitutionOffer> claimed,
  })
  _load(List<ScheduleWindow> windows) {
    // An event moved to another week comes in both weeks: once is enough.
    final events = <String, ScheduleEvent>{};
    final requests = <String, SubstitutionRequest>{};
    final offers = <String, SubstitutionOffer>{};
    final claimed = <String, SubstitutionOffer>{};
    Object? error;
    var loading = false;
    for (final window in windows) {
      final value = ref.watch(trainerScheduleEventsProvider(_query(window)));
      if (value.hasError && !value.hasValue) {
        error ??= value.error;
      } else if (value.value case final list?) {
        for (final event in list) {
          events.putIfAbsent(event.id, () => event);
        }
      } else {
        loading = true;
      }
      for (final request
          in ref.watch(ownSubstitutionsProvider(_query(window))).value ??
              const <SubstitutionRequest>[]) {
        requests[request.id] = request;
      }
      for (final offer
          in ref
                  .watch(
                    substitutionOffersProvider(_offers(window, mine: false)),
                  )
                  .value ??
              const <SubstitutionOffer>[]) {
        offers[offer.id] = offer;
      }
      for (final offer
          in ref
                  .watch(
                    substitutionOffersProvider(_offers(window, mine: true)),
                  )
                  .value ??
              const <SubstitutionOffer>[]) {
        claimed[offer.id] = offer;
      }
    }
    return (
      events: error != null || loading ? null : events.values.toList(),
      error: error,
      requests: requests.values.toList(),
      offers: offers.values.toList(),
      claimed: claimed.values.toList(),
    );
  }

  Future<void> _refresh() async {
    if (trainerOverviewScope(ref.read(authControllerProvider)) !=
        widget.scope) {
      return;
    }
    for (final window in {..._listWeeks, if (_expanded) ..._monthWeeks}) {
      final query = _query(window);
      ref.invalidate(
        ownScheduleProvider((
          accountId: widget.scope.accountId,
          window: window,
        )),
      );
      ref.invalidate(ownPersonalTrainingsProvider(query));
      ref.invalidate(ownSubstitutionsProvider(query));
      ref.invalidate(substitutionOffersProvider(_offers(window, mine: false)));
      ref.invalidate(substitutionOffersProvider(_offers(window, mine: true)));
      ref.invalidate(trainerScheduleEventsProvider(query));
    }
    ref.invalidate(scheduleChangesProvider(TrainerChanges(widget.scope)));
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

  /// Scrolls the list to the selected day, or to the next day with entries.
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

  /// After the trainer scrolls the list, the strip follows the day at the
  /// top.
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

  /// Whether the calendar already shows today: its week, and in the month
  /// view also its month.
  bool get _showsToday =>
      weekStart(_selected) == weekStart(_today) &&
      (!_expanded ||
          (_selected.year == _today.year && _selected.month == _today.month));

  void _goToToday() {
    setState(() => _expanded = false);
    _select(_today);
  }

  void _openEventById(String eventId) =>
      showTrainerClassSheet(context, eventId: eventId);

  void _openTraining(TraineeTraining training) {
    final checkedAt =
        ref
            .read(
              ownPersonalTrainingsProvider(
                _query(_week(weekStart(training.startsAt))),
              ),
            )
            .value
            ?.checkedAt ??
        _now;
    showTraineeTraining(context, training, checkedAt);
  }

  void _openOffer(SubstitutionOffer offer) =>
      showSubstitutionOfferSheet(context, scope: widget.scope, id: offer.id);

  /// "+": what to add, then the form of that kind.
  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    final path = await showAppSheet<String>(
      context,
      builder: (context) => AppSheet(
        title: l10n.trainerScheduleAddTitle,
        titleSmall: true,
        children: [
          SizedBox(height: context.ct.spacing.section),
          for (final (i, (label, path)) in [
            (l10n.eventKindClass, trainerAddClassPath),
            (l10n.eventKindPersonalTraining, trainerAddPersonalTrainingPath),
            (l10n.eventKindConsultation, trainerAddConsultationPath),
          ].indexed)
            AppRow(
              title: label,
              horizontalPadding: 0,
              bottomLine: i == 2,
              onTap: () => Navigator.of(context).pop(path),
            ),
        ],
      ),
    );
    if (!mounted || path == null) return;
    // Back on the Grafik on the new item's day, with its sheet when known.
    final added = await context.push<AddedItem>(path);
    if (!mounted || added == null) return;
    _select(added.day);
    if (added.eventId case final eventId?) _openEventById(eventId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final serviceTypes =
        ref.watch(scheduleServiceTypesProvider).value ?? const {};
    final shown = _load(_listWeeks);
    final marked = _expanded ? _load(_monthWeeks) : shown;
    final rows = shown.events == null
        ? null
        : _rows(context, shown, serviceTypes, filtered: true);
    final markRows = marked.events == null
        ? (rows ?? const <_Row>[])
        : _rows(context, marked, serviceTypes, filtered: false);

    final options = serviceTypeFilterOptions(
      serviceTypes,
      selectedLevels: _filter.levels,
      selectedAgeGroups: _filter.ageGroups,
    );
    final filters = TrainerScheduleFilters(
      filter: _filter,
      rooms: {
        for (final event in shown.events ?? const <ScheduleEvent>[])
          ...event.roomNames,
      }.toList(),
      levels: options.levels,
      ageGroups: options.ageGroups,
      onChanged: (filter) {
        if (mounted) setState(() => _filter = filter);
      },
    );
    final next = _nextBar(shown.events ?? const []);

    return Scaffold(
      appBar: ClientTabHeader(
        title: l10n.navSchedule,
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
            key: const Key('schedule-today'),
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
            onPressed: () => filters.open(context),
          ),
          HeaderIconButton(
            icon: Icons.add,
            tooltip: l10n.trainerScheduleAddTitle,
            onPressed: _add,
          ),
        ],
      ),
      body: Column(
        children: [
          CalendarStrip(
            selected: _selected,
            today: _today,
            expanded: _expanded,
            marks: _marks(markRows),
            onSelect: _select,
            onExpandedChanged: (value) => setState(() => _expanded = value),
            progress: _calendarOpen,
            changeLegend: l10n.calendarLegendSubstitution,
          ),
          _ChangesStrip(
            owner: TrainerChanges(widget.scope),
            onOpen: _openEventById,
          ),
          if (next != null)
            // The next bar folds away while the month opens.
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
              child: shown.error != null
                  ? ClassesLoadError(onRetry: _refresh)
                  : rows == null
                  ? const Center(child: CircularProgressIndicator())
                  : _list(context, rows),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, List<_Row> rows) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final byDay = <DateTime, List<_Row>>{};
    for (final row in rows) {
      byDay.putIfAbsent(row.day, () => []).add(row);
    }
    final days = byDay.keys.toList()..sort();
    _dayKeys.removeWhere((day, _) => !byDay.containsKey(day));
    final more = Padding(
      padding: EdgeInsets.symmetric(vertical: ct.spacing.l),
      child: Center(
        child: AppButton.ghost(
          label: l10n.classesShowNextWeek,
          onPressed: () => setState(() => _weeks++),
        ),
      ),
    );
    return NotificationListener<ScrollEndNotification>(
      onNotification: _onScrollEnd,
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          controller: _listController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (days.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: ct.spacing.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.trainerScheduleEmpty,
                          textAlign: TextAlign.center,
                          style: ct.text.body,
                        ),
                        more,
                      ],
                    ),
                  ),
                ),
              ),
            for (final day in days)
              SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: KeyedSubtree(
                      key: _dayKeys.putIfAbsent(day, GlobalKey.new),
                      child: DayHeader(
                        day: day,
                        today: _today,
                        note: day.isBefore(_today)
                            ? l10n.trainerScheduleDayPast
                            : _ownCount(byDay[day]!) == 0
                            ? null
                            : l10n.trainerScheduleDayCount(
                                _ownCount(byDay[day]!),
                              ),
                      ),
                    ),
                  ),
                  SliverList.list(
                    children: [
                      for (final (i, row) in byDay[day]!.indexed)
                        ClassEntryRow(
                          key: ValueKey(row.entry.key),
                          entry: row.entry,
                          showStart:
                              i == 0 ||
                              byDay[day]![i - 1].entry.startsAt !=
                                  row.entry.startsAt,
                        ),
                    ],
                  ),
                ],
              ),
            if (days.isNotEmpty) SliverToBoxAdapter(child: more),
          ],
        ),
      ),
    );
  }

  static int _ownCount(List<_Row> rows) => rows.where((r) => r.own).length;

  Map<DateTime, DayMarks> _marks(List<_Row> rows) {
    final own = <DateTime>{};
    final substitution = <DateTime>{};
    for (final row in rows) {
      if (row.entry.cancelled) continue;
      if (row.own) own.add(row.day);
      if (row.substitution) substitution.add(row.day);
    }
    return {
      for (final day in {...own, ...substitution})
        day: DayMarks(
          own: own.contains(day),
          substitution: substitution.contains(day),
        ),
    };
  }

  /// Whether someone else runs the trainer's event this once: the schedule
  /// shows it where the trainer expects it, but not as theirs.
  bool _handedOver(ScheduleEvent event) =>
      _staffId != null &&
      event.seriesChange?.usualInstructors != null &&
      event.staff.every((person) => person.staffId != _staffId);

  List<_Row> _rows(
    BuildContext context,
    ({
      List<ScheduleEvent>? events,
      Object? error,
      List<SubstitutionRequest> requests,
      List<SubstitutionOffer> offers,
      List<SubstitutionOffer> claimed,
    })
    data,
    Map<String, ScheduleServiceType> serviceTypes, {
    required bool filtered,
  }) {
    final l10n = AppLocalizations.of(context);
    final c = context.ct.colors;
    final events = data.events ?? const <ScheduleEvent>[];
    final requests = {
      for (final request in data.requests)
        if (request.status == 'OPEN' || request.status == 'CLAIMED')
          request.eventId: request,
    };
    final ownIds = {for (final event in events) substitutionEventId(event)};
    final rows = <_Row>[];
    for (final event in events) {
      if (filtered && !_filter.matches(event, _staffId, serviceTypes)) {
        continue;
      }
      final request = requests[substitutionEventId(event)];
      rows.add((
        day: _dateOnly(event.startsAt),
        entry: _eventEntry(l10n, c, event, request),
        own: !_handedOver(event),
        substitution: request != null,
      ));
    }
    // Offers of other trainers' events; the trainer's own are above.
    final offers = <String, (SubstitutionOffer, bool)>{
      for (final offer in data.offers)
        if (offer.status == 'OPEN') offer.id: (offer, false),
      for (final offer in data.claimed)
        if (offer.status == 'CLAIMED') offer.id: (offer, true),
    };
    for (final (offer, claimed) in offers.values) {
      if (ownIds.contains(offer.eventId)) continue;
      rows.add((
        day: _dateOnly(offer.startsAt),
        entry: _offerEntry(l10n, c, offer, claimed: claimed),
        own: false,
        substitution: true,
      ));
    }
    rows.sort((a, b) => a.entry.startsAt.compareTo(b.entry.startsAt));
    return rows;
  }

  Color _kindColor(ClientPalette c, EventKind kind) => switch (kind) {
    EventKind.personalTraining => c.personalMarker,
    EventKind.consultation => c.consultationMarker,
    _ => c.groupMarker,
  };

  static final _time = DateFormat('HH:mm');

  String _title(AppLocalizations l10n, ScheduleEvent event) =>
      event.title ??
      event.serviceTypeName ??
      (event.kind == EventKind.personalTraining
          ? l10n.eventKindPersonalTraining
          : event.kind == EventKind.consultation
          ? l10n.eventKindConsultation
          : l10n.trainerScheduleUntitled);

  /// Who the entry is with: the trainee, the guest of a consultation.
  String? _who(AppLocalizations l10n, ScheduleEvent event) {
    if (event is TraineeTraining) {
      return event.customerName ?? l10n.traineeOverviewParticipant;
    }
    if (event.kind == EventKind.consultation) {
      final guest = event.guestName?.trim();
      return guest == null || guest.isEmpty
          ? l10n.trainerScheduleNoGuest
          : l10n.trainerScheduleGuest(guest);
    }
    return null;
  }

  /// The orange line, the first that applies.
  String? _change(
    AppLocalizations l10n,
    ScheduleEvent event,
    SubstitutionRequest? request,
  ) {
    if (event.status == EventStatus.cancelled) return null;
    if (request != null) {
      if (request.status == 'OPEN') return l10n.trainerScheduleRequestOpen;
      final substitute = request.substituteTrainer;
      return substitute == null
          ? l10n.trainerScheduleRequestClaimed
          : l10n.trainerScheduleRequestClaimedBy(substitute);
    }
    if (_handedOver(event)) {
      final leads = [
        for (final person in event.staff)
          if (person.isLead && person.displayName != null) person.displayName!,
      ];
      return l10n.changeHandedOver(leads.join(', '));
    }
    if (event.seriesChange?.usualInstructors case final usual?
        when usual.isNotEmpty) {
      return l10n.changeStandIn(usual.join(', '));
    }
    if (event.seriesChange?.usualStartsAt case final usual?) {
      final sameDay = _dateOnly(usual) == _dateOnly(event.startsAt);
      return l10n.trainerScheduleRescheduled(
        DateFormat(sameDay ? 'HH:mm' : 'EEE d.MM HH:mm', 'pl').format(usual),
      );
    }
    if (event is TraineeTraining && !event.endsAt.isAfter(_now)) {
      if (event.settlementStatus == 'DISPUTED') {
        return l10n.trainerScheduleDisputed;
      }
      if (event.settlementStatus != 'FINAL') {
        return l10n.trainerScheduleNotSettled;
      }
    }
    return null;
  }

  EntryAside? _aside(AppLocalizations l10n, ScheduleEvent event) {
    if (event.status == EventStatus.cancelled) return null;
    final group =
        event.kind == EventKind.groupClass || event.kind == EventKind.workshop;
    // A class is completed once its attendance is recorded.
    if (group &&
        !event.endsAt.isAfter(_now) &&
        event.status == EventStatus.scheduled) {
      return TextAside(l10n.trainerScheduleAttendance);
    }
    final minutes = event.startsAt.difference(_now).inMinutes;
    if (event.startsAt.isAfter(_now) &&
        minutes < 60 &&
        _dateOnly(event.startsAt) == _dateOnly(_now)) {
      return TextAside(l10n.classesStartsIn(minutes < 1 ? 1 : minutes));
    }
    if (group && event.participantCount != null) {
      return CountAside(event.participantCount!, event.capacity);
    }
    return null;
  }

  ClassEntry _eventEntry(
    AppLocalizations l10n,
    ClientPalette c,
    ScheduleEvent event,
    SubstitutionRequest? request,
  ) {
    final cancelled = event.status == EventStatus.cancelled;
    final handedOver = _handedOver(event);
    final who = _who(l10n, event);
    return ClassEntry(
      key: event.id,
      startsAt: event.startsAt,
      endsAt: event.endsAt,
      title: _title(l10n, event),
      color: _kindColor(c, event.kind),
      lines: [
        ?who,
        if (cancelled)
          l10n.eventStatusCancelled
        else if (event.roomNames.isNotEmpty)
          event.roomNames.join(', '),
      ],
      change: _change(l10n, event, request),
      aside: _aside(l10n, event),
      dimmed: handedOver,
      cancelled: cancelled,
      onTap: handedOver
          ? null
          : event is TraineeTraining
          ? () => _openTraining(event)
          : () => _openEventById(event.id),
      // Held down: adds the event to the phone's calendar (#121).
      onLongPress: handedOver || !canAddToDeviceCalendar(event)
          ? null
          : () => showAddToCalendarSheet(context, ref, event),
    );
  }

  ClassEntry _offerEntry(
    AppLocalizations l10n,
    ClientPalette c,
    SubstitutionOffer offer, {
    required bool claimed,
  }) => ClassEntry(
    key: 'offer-${offer.id}',
    startsAt: offer.startsAt,
    endsAt: offer.endsAt,
    title: offer.title,
    color: c.orange,
    lines: [if (offer.rooms.isNotEmpty) offer.rooms],
    change: claimed
        ? l10n.trainerScheduleOfferClaimed
        : l10n.trainerScheduleOfferOpen(offer.originalTrainer),
    dimmed: !claimed,
    onTap: () => _openOffer(offer),
  );

  /// The entry running now, else today's next one, as the bar above the
  /// list.
  Widget? _nextBar(List<ScheduleEvent> events) {
    final l10n = AppLocalizations.of(context);
    final now = _now;
    final own = [
      for (final event in events)
        if (event.status != EventStatus.cancelled && !_handedOver(event)) event,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final running = own
        .where((e) => !e.startsAt.isAfter(now) && e.endsAt.isAfter(now))
        .firstOrNull;
    final ScheduleEvent event;
    final String when;
    if (running != null) {
      event = running;
      when = [
        l10n.trainerScheduleNow(_time.format(running.endsAt)),
        if (running.participantCount case final count?)
          l10n.trainerSchedulePeople(count),
      ].join(' · ');
    } else {
      final next = own
          .where(
            (e) =>
                e.startsAt.isAfter(now) &&
                _dateOnly(e.startsAt) == _dateOnly(now),
          )
          .firstOrNull;
      if (next == null) return null;
      event = next;
      final minutes = next.startsAt.difference(now).inMinutes;
      when = [
        l10n.classesNextToday(_time.format(next.startsAt)),
        if (minutes < 60) l10n.classesStartsIn(minutes < 1 ? 1 : minutes),
      ].join(' · ');
    }
    return NextClassBar(
      when: when,
      title: _title(l10n, event),
      onTap: () => switch (event) {
        final TraineeTraining training => _openTraining(training),
        _ => _openEventById(event.id),
      },
    );
  }
}

/// The open notices about changes in the trainer's classes, as an info strip
/// that opens their list.
class _ChangesStrip extends ConsumerWidget {
  const _ChangesStrip({required this.owner, required this.onOpen});

  final ChangesOwner owner;
  final ValueChanged<String> onOpen;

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
          builder: (sheetContext) => ScheduleChangesSheet(
            owner: owner,
            onOpen: (eventId) {
              Navigator.of(sheetContext).pop();
              onOpen(eventId);
            },
          ),
        ),
      ),
    );
  }
}
