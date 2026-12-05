import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';
import 'package:mobile/features/schedule/data/series_changes.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/schedule/presentation/client/calendar_strip.dart';
import 'package:mobile/features/schedule/presentation/client/class_day_list.dart';
import 'package:mobile/features/schedule/presentation/client/classes_bars.dart';
import 'package:mobile/features/schedule/presentation/substitution_offer_sheet.dart';
import 'package:mobile/features/schedule/presentation/trainer_schedule_filter.dart';
import 'package:mobile/features/schedule/presentation/trainer_schedule_screen.dart';
import 'package:mobile/features/schedule/presentation/widgets/schedule_calendar.dart';
import 'package:mobile/features/trainings/data/event_participants_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/trainer_class_sheet.dart';
import 'package:mobile/features/trainings/presentation/trainer_personal_sheet.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

const _session = Session(
  accountId: 'trainer-account',
  displayName: 'Anna Kowalska',
  roles: [AppRole.trainer],
  activeRole: AppRole.trainer,
  staffProfileId: 'staff-1',
  profiles: [],
  activeProfileId: null,
);

class _SignedInAuthController extends AuthController {
  @override
  AuthState build() => const Authenticated(_session);
}

class _FakeScheduleApi implements ScheduleApi {
  _FakeScheduleApi(this.events);

  final List<ScheduleEvent> events;
  final windows = <ScheduleWindow>[];
  bool fails = false;

  @override
  Future<List<ScheduleEvent>> fetchOwnEvents(ScheduleWindow window) async {
    windows.add(window);
    if (fails) {
      throw const ApiException(statusCode: 500, message: 'Server error');
    }
    return [
      for (final event in events)
        if (event.startsAt.isBefore(window.to) &&
            event.endsAt.isAfter(window.from))
          event,
    ];
  }

  @override
  Future<ScheduleEvent> fetchOwnEvent(String eventId) async =>
      events.singleWhere((event) => event.id == eventId);
}

class _FakeServiceTypesApi implements ScheduleServiceTypesApi {
  const _FakeServiceTypesApi(this.types);

  final List<ScheduleServiceType> types;

  @override
  Future<Map<String, ScheduleServiceType>> fetchAll() async => {
    for (final type in types) type.id: type,
  };
}

class _FakeParticipantsApi implements EventParticipantsApi {
  final eventIds = <String>[];

  @override
  Future<EventAttendance> fetchAttendance(String eventId) async {
    eventIds.add(eventId);
    return EventAttendance(
      eventStatus: EventStatus.scheduled,
      markingOpensAt: DateTime(2100),
      markingClosesAt: DateTime(2100, 1, 2),
      markingOpen: false,
      participants: const [],
    );
  }

  @override
  Future<EventAttendance> mark(String eventId, Map<String, Attendance> marks) =>
      throw UnimplementedError();

  @override
  Future<EventAttendance> complete(String eventId) =>
      throw UnimplementedError();
}

/// A Wednesday; the list opens on its week (from Monday the 4th) and the
/// next one.
final _today = DateTime(2030, 11, 6);
final _now = DateTime(2030, 11, 6, 8);
final _monday = DateTime(2030, 11, 4);

DateTime _at(int day, int hour, [int minute = 0]) =>
    DateTime(2030, 11, day, hour, minute);

ScheduleEvent _event(
  String title,
  EventKind kind,
  DateTime startsAt, {
  String? id,
  EventStatus status = EventStatus.scheduled,
  bool isLead = true,
  String staffId = 'staff-1',
  String staffName = 'Anna Kowalska',
  String room = 'Pole room',
  String? serviceTypeId,
  int? participantCount,
  String? guestName,
  SeriesChange? seriesChange,
  Duration length = const Duration(hours: 1),
}) {
  return ScheduleEvent(
    id: id ?? title,
    kind: kind,
    status: status,
    title: title,
    serviceTypeName: null,
    serviceTypeId: serviceTypeId,
    startsAt: startsAt,
    endsAt: startsAt.add(length),
    capacity: 10,
    staff: [
      EventStaff(staffId: staffId, displayName: staffName, isLead: isLead),
    ],
    roomNames: [room],
    participantCount: participantCount,
    guestName: guestName,
    seriesChange: seriesChange,
  );
}

SubstitutionRequest _request(
  String eventId,
  String status, {
  String? substitute,
}) => SubstitutionRequest(
  id: 'request-$eventId',
  eventId: eventId,
  status: status,
  reason: null,
  createdAt: _monday,
  canCancel: true,
  substituteTrainer: substitute,
);

SubstitutionOffer _offer(
  String id,
  String title,
  DateTime startsAt, {
  String eventId = 'other-event',
  String status = 'OPEN',
}) => SubstitutionOffer(
  id: id,
  eventId: eventId,
  version: 1,
  status: status,
  kind: 'GROUP_CLASS',
  title: title,
  rooms: 'Sala B',
  startsAt: startsAt,
  endsAt: startsAt.add(const Duration(hours: 1)),
  originalTrainer: 'Beata Lis',
  approvalRequired: true,
  canClaim: status == 'OPEN',
  canWithdraw: status == 'CLAIMED',
);

TraineeTraining _training(
  ScheduleEvent event, {
  required String customer,
  String settlement = 'OPEN',
}) => TraineeTraining(
  event: event,
  reservationId: 'reservation-$customer',
  customerId: customer,
  customerName: customer,
  trainerConfirmedAt: null,
  clientConfirmedAt: null,
  attendance: 'PRESENT',
  settlementStatus: settlement,
  funding: 'PASS_RESERVED',
  passId: 'pass',
  passName: 'Pakiet PT',
  requiresAttention: false,
);

/// The row of [title], to look inside it.
Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(ClassEntryRow));

ClassEntry _entry(WidgetTester tester, String title) =>
    tester.widget<ClassEntryRow>(_row(title)).entry;

void main() {
  late _FakeParticipantsApi participantsApi;

  setUp(() => participantsApi = _FakeParticipantsApi());

  Future<_FakeScheduleApi> pumpScreen(
    WidgetTester tester,
    List<ScheduleEvent> events, {
    List<ScheduleServiceType> serviceTypes = const [],
    List<SubstitutionRequest> requests = const [],
    List<SubstitutionOffer> offers = const [],
    List<SubstitutionOffer> claimed = const [],
    List<TraineeTraining> trainings = const [],
    DateTime? now,
    bool fails = false,
    DateTime? day,
    String? offerId,
    String? eventId,
  }) async {
    // Tall enough for two weeks of events without scrolling.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _FakeScheduleApi(events)..fails = fails;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          scheduleApiProvider.overrideWithValue(api),
          scheduleChangesProvider.overrideWith(
            (ref, owner) => Stream.value([]),
          ),
          ownPersonalTrainingsProvider.overrideWith(
            (ref, query) async => PersonalTrainingsSnapshot(
              checkedOn: query.window.from,
              checkedAt: now ?? _now,
              items: [
                for (final training in trainings)
                  if (!training.startsAt.isBefore(query.window.from) &&
                      training.startsAt.isBefore(query.window.to))
                    training,
              ],
            ),
          ),
          ownSubstitutionsProvider.overrideWith((ref, query) async => requests),
          substitutionOffersProvider.overrideWith(
            (ref, query) async => query.mine ? claimed : offers,
          ),
          substitutionOfferProvider.overrideWith(
            (ref, query) async =>
                [...offers, ...claimed].singleWhere((o) => o.id == query.id),
          ),
          traineeOverviewProvider.overrideWith(
            (ref, query) async => TraineeOverviewDetails(
              checkedOn: _today,
              checkedAt: _now,
              trainee: TraineeOverview(
                customerId: query.customerId,
                displayName: query.customerId,
                isActive: true,
                availability: 'AVAILABLE',
                primaryPassId: null,
                passes: const [],
                nextTraining: null,
                attentionTraining: null,
              ),
            ),
          ),
          ownSubstitutionStateProvider.overrideWith(
            (ref, query) async => const SubstitutionState(canRequest: false),
          ),
          eventParticipantsApiProvider.overrideWithValue(participantsApi),
          scheduleServiceTypesApiProvider.overrideWithValue(
            _FakeServiceTypesApi(serviceTypes),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('pl'),
          home: TrainerScheduleScreen(
            today: _today,
            now: now ?? _now,
            day: day,
            offerId: offerId,
            eventId: eventId,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('lists two weeks of entries with who, room and count', (
    tester,
  ) async {
    final api = await pumpScreen(tester, [
      _event(
        'Pole dance',
        EventKind.groupClass,
        _at(6, 18),
        participantCount: 6,
      ),
      // Starts with Pole dance; the server does not say how many come.
      _event('Stretching', EventKind.groupClass, _at(6, 18), room: 'Sala A'),
      _event(
        'Konsultacja wstępna',
        EventKind.consultation,
        _at(7, 10),
        guestName: 'Ewa Nowak',
      ),
      _event('Konsultacja bez gościa', EventKind.consultation, _at(7, 12)),
      _event(
        'Odwołane zajęcia',
        EventKind.groupClass,
        _at(12, 9),
        status: EventStatus.cancelled,
      ),
    ]);

    expect(api.windows, [
      (from: _monday, to: DateTime(2030, 11, 11)),
      (from: DateTime(2030, 11, 11), to: DateTime(2030, 11, 18)),
    ]);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Grafik'), findsOneWidget);

    // The second class at 18:00 does not repeat the start time.
    expect(
      find.descendant(
        of: find.byType(ClassEntryRow),
        matching: find.text('18:00'),
      ),
      findsOneWidget,
    );
    expect(find.text('do 19:00'), findsNWidgets(2));
    expect(
      find.descendant(of: _row('Pole dance'), matching: find.text('Pole room')),
      findsOneWidget,
    );
    final count = _entry(tester, 'Pole dance').aside;
    expect(count, isA<CountAside>());
    expect((count! as CountAside).count, 6);
    expect((count as CountAside).capacity, 10);
    expect(_entry(tester, 'Stretching').aside, isNull);

    expect(
      find.descendant(
        of: _row('Konsultacja wstępna'),
        matching: find.text('Gość: Ewa Nowak'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _row('Konsultacja bez gościa'),
        matching: find.text('Bez gościa'),
      ),
      findsOneWidget,
    );
    expect(_entry(tester, 'Odwołane zajęcia').cancelled, isTrue);

    expect(find.text('2 wydarzenia'), findsNWidgets(2));
    expect(find.text('1 wydarzenie'), findsOneWidget);
    // Kinds have their own colours.
    expect(
      _entry(tester, 'Pole dance').color,
      isNot(_entry(tester, 'Konsultacja wstępna').color),
    );
  });

  testWidgets('a past day is marked and an unfinished class asks for '
      'attendance', (tester) async {
    await pumpScreen(tester, [
      _event('Niezamknięte', EventKind.groupClass, _at(4, 10)),
      _event(
        'Zamknięte',
        EventKind.groupClass,
        _at(4, 12),
        status: EventStatus.completed,
      ),
    ]);

    expect(find.text('minione'), findsOneWidget);
    final open = _entry(tester, 'Niezamknięte').aside;
    expect(open, isA<TextAside>());
    expect(
      find.descendant(
        of: _row('Niezamknięte'),
        matching: find.text('obecność'),
      ),
      findsOneWidget,
    );
    expect(_entry(tester, 'Zamknięte').aside, isNull);
  });

  testWidgets('each change line, the first that applies', (tester) async {
    final pastPt = _event(
      'PT rano',
      EventKind.personalTraining,
      _at(5, 8),
      id: 'pt-1',
    );
    final disputedPt = _event(
      'PT wieczorem',
      EventKind.personalTraining,
      _at(5, 19),
      id: 'pt-2',
    );
    await pumpScreen(
      tester,
      [
        _event('Szukam', EventKind.groupClass, _at(6, 10), id: 'e-open'),
        _event('Przejęte', EventKind.groupClass, _at(6, 11), id: 'e-claimed'),
        _event('Bez nazwiska', EventKind.groupClass, _at(6, 12), id: 'e-anon'),
        _event(
          'Przeniesione',
          EventKind.groupClass,
          _at(6, 18, 30),
          seriesChange: SeriesChange(
            usualStartsAt: _at(6, 17),
            usualEndsAt: _at(6, 18),
          ),
        ),
        _event(
          'Oddane',
          EventKind.groupClass,
          _at(6, 20),
          staffId: 'staff-2',
          staffName: 'Marek Nowak',
          seriesChange: const SeriesChange(usualInstructors: ['Anna Kowalska']),
        ),
        _event(
          'Za kogoś',
          EventKind.groupClass,
          _at(7, 9),
          seriesChange: const SeriesChange(usualInstructors: ['Beata Lis']),
        ),
        pastPt,
        disputedPt,
      ],
      trainings: [
        _training(pastPt, customer: 'Tomasz'),
        _training(disputedPt, customer: 'Ola', settlement: 'DISPUTED'),
      ],
      requests: [
        _request('e-open', 'OPEN'),
        _request('e-claimed', 'CLAIMED', substitute: 'Ola Nowak'),
        // The server may not name the trainer who took it.
        _request('e-anon', 'CLAIMED'),
        // A cancelled request has no line.
        _request('Przeniesione', 'CANCELLED'),
      ],
      offers: [
        _offer('offer-1', 'Cudza klasa', _at(7, 18)),
        // An offer of the trainer's own event shows as that event only.
        _offer('offer-own', 'Szukam', _at(6, 10), eventId: 'e-open'),
      ],
      claimed: [_offer('offer-2', 'Zgłoszona', _at(8, 18), status: 'CLAIMED')],
    );

    String? change(String title) => _entry(tester, title).change;

    expect(change('Szukam'), 'Szukasz zastępstwa');
    expect(_row('Szukam'), findsOneWidget);
    expect(change('Przejęte'), 'Przejmie Ola Nowak · czeka na decyzję studia');
    expect(
      change('Bez nazwiska'),
      'Zgłoszono przejęcie · czeka na decyzję studia',
    );
    expect(change('Przeniesione'), 'Nowy termin · było 17:00');
    expect(change('Oddane'), 'Prowadzi Marek Nowak (zastępstwo)');
    expect(_entry(tester, 'Oddane').dimmed, isTrue);
    expect(_entry(tester, 'Oddane').onTap, isNull);
    expect(change('Za kogoś'), 'Zastępstwo za: Beata Lis');
    expect(change('PT rano'), 'Nie rozliczono z pakietu');
    expect(change('PT wieczorem'), 'Klient zgłosił niezgodność');
    expect(
      find.descendant(of: _row('PT rano'), matching: find.text('Tomasz')),
      findsOneWidget,
    );
    expect(change('Cudza klasa'), 'Zastępstwo do przejęcia · za Beata Lis');
    expect(
      change('Zgłoszona'),
      'Zgłosiłeś przejęcie · czeka na decyzję studia',
    );
    // The orange lines are on screen too.
    expect(find.text('Szukasz zastępstwa'), findsOneWidget);
  });

  testWidgets('an offer to take over is dimmed, orange and marks its day', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      [_event('Pole dance', EventKind.groupClass, _at(6, 18))],
      offers: [_offer('offer-1', 'Cudza klasa', _at(7, 18))],
      claimed: [_offer('offer-2', 'Zgłoszona', _at(8, 18), status: 'CLAIMED')],
    );

    final offer = _entry(tester, 'Cudza klasa');
    final orange = ClientTheme.of(Brightness.light).colors.orange;
    expect(offer.dimmed, isTrue);
    expect(offer.color, orange);
    expect(offer.onTap, isNotNull);
    expect(_entry(tester, 'Zgłoszona').dimmed, isFalse);
    expect(_entry(tester, 'Pole dance').dimmed, isFalse);
    expect(
      find.descendant(of: _row('Cudza klasa'), matching: find.text('Sala B')),
      findsOneWidget,
    );

    final marks = tester
        .widget<CalendarStrip>(find.byType(CalendarStrip))
        .marks;
    expect(marks[_at(6, 0)]!.own, isTrue);
    expect(marks[_at(6, 0)]!.substitution, isFalse);
    expect(marks[_at(7, 0)]!.own, isFalse);
    expect(marks[_at(7, 0)]!.substitution, isTrue);
    // The month's legend names the orange mark.
    expect(
      tester.widget<CalendarStrip>(find.byType(CalendarStrip)).changeLegend,
      'zastępstwo',
    );
    // Only the trainer's own entries count in the day header.
    expect(find.text('1 wydarzenie'), findsOneWidget);
  });

  testWidgets('"+" offers the three kinds to add', (tester) async {
    await pumpScreen(tester, const []);
    expect(find.text('W tych dniach nie masz nic w grafiku.'), findsOneWidget);

    await tester.tap(find.byTooltip('Dodaj do grafiku'));
    await tester.pumpAndSettle();

    expect(find.byType(AppSheet), findsOneWidget);
    expect(find.text('Dodaj do grafiku'), findsOneWidget);
    expect(find.byType(AppRow), findsNWidgets(3));
    for (final kind in [
      'Zajęcia grupowe',
      'Trening personalny',
      'Konsultacja',
    ]) {
      expect(
        find.descendant(of: find.byType(AppRow), matching: find.text(kind)),
        findsOneWidget,
      );
    }
  });

  testWidgets('the bar shows the class running now with its people', (
    tester,
  ) async {
    await pumpScreen(tester, [
      _event(
        'Poranna klasa',
        EventKind.groupClass,
        _at(6, 7, 30),
        participantCount: 5,
      ),
      _event('Później', EventKind.groupClass, _at(6, 18)),
    ]);
    final bar = tester.widget<NextClassBar>(find.byType(NextClassBar));
    expect(bar.when, 'Teraz · do 08:30 · 5 osób');
    expect(bar.title, 'Poranna klasa');
  });

  testWidgets('the bar shows the next class today and how soon it starts', (
    tester,
  ) async {
    await pumpScreen(tester, [
      _event('Wczoraj', EventKind.groupClass, _at(5, 18)),
      _event('Zaraz', EventKind.groupClass, _at(6, 8, 20)),
    ]);
    final bar = tester.widget<NextClassBar>(find.byType(NextClassBar));
    expect(bar.when, 'Dziś 08:20 · za 20 min');
    expect(bar.title, 'Zaraz');
    expect(
      find.descendant(of: _row('Zaraz'), matching: find.text('za 20 min')),
      findsOneWidget,
    );
  });

  testWidgets('without classes today there is no bar', (tester) async {
    await pumpScreen(tester, [
      _event('Jutro', EventKind.groupClass, _at(7, 18)),
    ]);
    expect(find.byType(NextClassBar), findsNothing);
  });

  testWidgets('tapping an event opens its sheet with participants', (
    tester,
  ) async {
    await pumpScreen(tester, [
      _event('Pole dance', EventKind.groupClass, _at(7, 18)),
    ]);

    await tester.tap(_row('Pole dance'));
    await tester.pumpAndSettle();

    expect(find.byType(TrainerClassSheet), findsOneWidget);
    expect(find.text('Uczestnicy'), findsOneWidget);
    expect(participantsApi.eventIds, ['Pole dance']);
  });

  DateTime selectedDay(WidgetTester tester) =>
      tester.widget<CalendarStrip>(find.byType(CalendarStrip)).selected;

  testWidgets('tapping an offer opens it over the schedule', (tester) async {
    await pumpScreen(
      tester,
      const [],
      offers: [_offer('offer-1', 'Cudza klasa', _at(7, 18))],
    );

    await tester.tap(_row('Cudza klasa'));
    await tester.pumpAndSettle();

    expect(find.byType(SubstitutionOfferSheet), findsOneWidget);
    expect(find.text('Zastępstwo do przejęcia'), findsOneWidget);
    expect(find.text('Prosi Beata Lis'), findsOneWidget);
  });

  testWidgets('a linked offer opens over its day', (tester) async {
    await pumpScreen(
      tester,
      const [],
      offers: [_offer('offer-1', 'Cudza klasa', _at(20, 18))],
      offerId: 'offer-1',
    );

    expect(find.byType(SubstitutionOfferSheet), findsOneWidget);
    expect(selectedDay(tester), DateTime(2030, 11, 20));
  });

  testWidgets('a linked event opens its sheet on its day', (tester) async {
    await pumpScreen(tester, [
      _event('Joga', EventKind.groupClass, _at(21, 9), id: 'e-21'),
    ], eventId: 'e-21');

    expect(find.byType(TrainerClassSheet), findsOneWidget);
    expect(participantsApi.eventIds, ['e-21']);
    expect(selectedDay(tester), DateTime(2030, 11, 21));
  });

  testWidgets('a linked personal training opens the training sheet', (
    tester,
  ) async {
    final event = _event(
      'Trening personalny',
      EventKind.personalTraining,
      _at(8, 10),
      id: 'pt-1',
    );
    await pumpScreen(
      tester,
      [event],
      trainings: [_training(event, customer: 'Monika')],
      eventId: 'pt-1',
    );

    expect(find.byType(TrainerPersonalSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TrainerPersonalSheet),
        matching: find.text('Monika'),
      ),
      findsOneWidget,
    );
    expect(selectedDay(tester), DateTime(2030, 11, 8));
  });

  testWidgets('a linked day without an event shows that day; an event '
      'gone from the schedule opens nothing', (tester) async {
    await pumpScreen(
      tester,
      const [],
      day: DateTime(2030, 11, 14),
      eventId: 'gone',
    );

    expect(find.byType(BottomSheet), findsNothing);
    expect(selectedDay(tester), DateTime(2030, 11, 14));
  });

  testWidgets('a failed fetch offers retry', (tester) async {
    final api = await pumpScreen(tester, [
      _event('Pole dance', EventKind.groupClass, _at(7, 18)),
    ], fails: true);
    expect(
      find.text('Nie udało się pobrać zajęć. Spróbuj ponownie.'),
      findsOneWidget,
    );

    api.fails = false;
    await tester.tap(find.text('Spróbuj ponownie'));
    await tester.pumpAndSettle();
    expect(find.text('Pole dance'), findsOneWidget);
  });

  Future<void> tapInSheet(WidgetTester tester, String text) async {
    final choice = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    await tester.ensureVisible(choice);
    await tester.tap(choice);
    await tester.pumpAndSettle();
  }

  testWidgets('filters by kind, role, room and cancelled events', (
    tester,
  ) async {
    await pumpScreen(tester, [
      _event('Pole dance', EventKind.groupClass, _at(7, 18)),
      _event(
        'Assisted workshop',
        EventKind.workshop,
        _at(7, 12),
        isLead: false,
        room: 'Gym',
      ),
      _event(
        'PT with Tomasz',
        EventKind.personalTraining,
        _at(7, 8),
        status: EventStatus.cancelled,
        room: 'Gym',
      ),
    ]);

    await tester.tap(find.byTooltip('Filtry'));
    await tester.pumpAndSettle();

    await tapInSheet(tester, 'Warsztaty');
    expect(find.text('Assisted workshop'), findsOneWidget);
    expect(find.text('Pole dance'), findsNothing);
    await tapInSheet(tester, 'Warsztaty');

    await tapInSheet(tester, 'Asystuję');
    expect(find.text('Assisted workshop'), findsOneWidget);
    expect(find.text('Pole dance'), findsNothing);
    await tapInSheet(tester, 'Prowadzę');
    expect(find.text('Assisted workshop'), findsNothing);
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('PT with Tomasz'), findsOneWidget);
    await tapInSheet(tester, 'Wszystkie');

    await tapInSheet(tester, 'Gym');
    expect(find.text('Pole dance'), findsNothing);
    expect(find.text('PT with Tomasz'), findsOneWidget);

    await tapInSheet(tester, 'Pokaż odwołane');
    expect(find.text('PT with Tomasz'), findsNothing);
    expect(find.text('Assisted workshop'), findsOneWidget);

    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filtry (2)'), findsOneWidget);

    await tester.tap(find.byTooltip('Filtry (2)'));
    await tester.pumpAndSettle();
    await tapInSheet(tester, 'Wyczyść');
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filtry'), findsOneWidget);
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('PT with Tomasz'), findsOneWidget);
  });

  testWidgets('filters by service level and age group', (tester) async {
    await pumpScreen(
      tester,
      [
        _event(
          'Pole dance',
          EventKind.groupClass,
          _at(7, 18),
          serviceTypeId: 'pole-beginner',
        ),
        _event(
          'Kids acrobatics',
          EventKind.groupClass,
          _at(7, 16),
          serviceTypeId: 'kids-acro',
        ),
        _event('Consultation', EventKind.consultation, _at(7, 10)),
      ],
      serviceTypes: const [
        ScheduleServiceType(
          id: 'pole-beginner',
          level: 'BEGINNER',
          minAge: 16,
          maxAge: null,
        ),
        ScheduleServiceType(
          id: 'kids-acro',
          level: 'INTERMEDIATE',
          minAge: 6,
          maxAge: 12,
        ),
      ],
    );

    await tester.tap(find.byTooltip('Filtry'));
    await tester.pumpAndSettle();
    expect(find.text('Poziom'), findsOneWidget);
    expect(find.text('Grupa wiekowa'), findsOneWidget);

    await tapInSheet(tester, 'Początkujący');
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('Kids acrobatics'), findsNothing);
    // An event without a service has no level.
    expect(find.text('Consultation'), findsNothing);
    await tapInSheet(tester, 'Początkujący');

    await tapInSheet(tester, 'Dzieci');
    expect(find.text('Pole dance'), findsNothing);
    expect(find.text('Kids acrobatics'), findsOneWidget);
    expect(find.text('Consultation'), findsNothing);

    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filtry (1)'), findsOneWidget);
  });

  test('a role filter needs the trainer among the event staff', () {
    const filter = TrainerScheduleFilter(role: TrainerRoleFilter.lead);
    final led = _event('a', EventKind.groupClass, _today);
    final assisted = _event('b', EventKind.groupClass, _today, isLead: false);

    expect(filter.matches(led, 'staff-1'), isTrue);
    expect(filter.matches(assisted, 'staff-1'), isFalse);
    expect(filter.matches(led, 'someone-else'), isFalse);
    expect(const TrainerScheduleFilter().activeCount, 0);
    expect(
      const TrainerScheduleFilter(
        kinds: {EventKind.workshop},
        showCancelled: false,
      ).activeCount,
      2,
    );
  });

  test('cancelled events are red and kinds have their own colours', () {
    final scheme = ColorScheme.fromSeed(seedColor: Colors.indigo);
    final group = _event('a', EventKind.groupClass, _today);
    final personal = _event('b', EventKind.personalTraining, _today);
    final cancelled = _event(
      'c',
      EventKind.groupClass,
      _today,
      status: EventStatus.cancelled,
    );

    expect(scheduleEventColor(cancelled, scheme), scheme.error);
    expect(
      scheduleEventColor(group, scheme),
      isNot(scheduleEventColor(personal, scheme)),
    );
    expect(scheduleEventColor(group, scheme), isNot(scheme.error));
  });
}
