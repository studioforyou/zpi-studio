import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/communication/presentation/new_group_chat_screen.dart';
import 'package:mobile/features/schedule/data/class_planning_api.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/schedule/presentation/reschedule_event_screen.dart';
import 'package:mobile/features/trainings/data/event_participants_api.dart';
import 'package:mobile/features/trainings/presentation/trainer_class_sheet.dart';
import 'package:mobile/features/trainings/presentation/widgets/attendance_row.dart';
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
  _FakeScheduleApi(this.event);

  ScheduleEvent event;
  bool fails = false;

  @override
  Future<List<ScheduleEvent>> fetchOwnEvents(ScheduleWindow window) async => [
    event,
  ];

  @override
  Future<ScheduleEvent> fetchOwnEvent(String eventId) async {
    if (fails) {
      throw const ApiException(statusCode: 404, message: 'Not found');
    }
    return event;
  }
}

class _FakeParticipantsApi implements EventParticipantsApi {
  _FakeParticipantsApi(this.participants);

  List<EventParticipant> participants;
  EventStatus status = EventStatus.scheduled;

  /// The trainer's time: before it by default, so attendance cannot be marked.
  DateTime opensAt = DateTime(2100);
  DateTime closesAt = DateTime(2100, 1, 2);
  bool markingOpen = false;

  bool fails = false;
  AttendanceException? rejection;

  /// Holds a mark back until completed, to see it before the answer.
  Completer<void>? gate;
  int calls = 0;
  final marks = <Map<String, Attendance>>[];
  int completions = 0;

  EventAttendance get _sheet => EventAttendance(
    eventStatus: status,
    markingOpensAt: opensAt,
    markingClosesAt: closesAt,
    markingOpen: markingOpen,
    participants: participants,
  );

  /// Opens the trainer's time until 23:59 today.
  void open() {
    final now = DateTime.now();
    opensAt = now.subtract(const Duration(hours: 1));
    closesAt = DateTime(now.year, now.month, now.day, 23, 59);
    markingOpen = true;
  }

  @override
  Future<EventAttendance> fetchAttendance(String eventId) async {
    calls++;
    if (fails) {
      throw const AttendanceException(statusCode: 500);
    }
    return _sheet;
  }

  @override
  Future<EventAttendance> mark(
    String eventId,
    Map<String, Attendance> marks,
  ) async {
    await gate?.future;
    if (rejection case final rejection?) throw rejection;
    this.marks.add(marks);
    participants = [
      for (final participant in participants)
        _participant(
          participant.displayName,
          attendance:
              marks[participant.reservationId] ?? participant.attendance,
        ),
    ];
    return _sheet;
  }

  @override
  Future<EventAttendance> complete(String eventId) async {
    completions++;
    status = EventStatus.completed;
    participants = [
      for (final participant in participants)
        _participant(
          participant.displayName,
          attendance: participant.attendance == Attendance.unmarked
              ? Attendance.present
              : participant.attendance,
        ),
    ];
    return _sheet;
  }
}

class _FakeSubstitutionApi extends SubstitutionApi {
  _FakeSubstitutionApi() : super(Dio());

  SubstitutionState state = const SubstitutionState(canRequest: true);
  final created = <String>[];
  final cancelled = <String>[];

  @override
  Future<SubstitutionState> fetchState(String eventId) async => state;

  @override
  Future<void> create(String eventId, String reason) async {
    created.add(reason);
    state = SubstitutionState(canRequest: false, request: _request('OPEN'));
  }

  @override
  Future<void> cancel(String requestId) async {
    cancelled.add(requestId);
    state = const SubstitutionState(canRequest: true);
  }
}

SubstitutionRequest _request(String status, {String? substitute}) =>
    SubstitutionRequest(
      id: 'request-1',
      eventId: 'event-1',
      status: status,
      reason: null,
      createdAt: DateTime(2026, 11, 1),
      canCancel: true,
      substituteTrainer: substitute,
    );

final _startsAt = DateTime(2026, 11, 3, 18);

ScheduleEvent _event({
  DateTime? startsAt,
  EventStatus status = EventStatus.scheduled,
  int? capacity = 10,
  EventKind kind = EventKind.groupClass,
  String? guestName,
  bool lead = true,
}) {
  final start = startsAt ?? _startsAt;
  return ScheduleEvent(
    id: 'event-1',
    kind: kind,
    guestName: guestName,
    status: status,
    title: 'Pole dance dla dzieci',
    serviceTypeName: 'Pole dance',
    startsAt: start,
    endsAt: start.add(const Duration(hours: 1)),
    capacity: capacity,
    staff: [
      EventStaff(
        staffId: lead ? 'staff-1' : 'staff-3',
        displayName: lead ? 'Anna Kowalska' : 'Ewa Lis',
        isLead: true,
      ),
      EventStaff(
        staffId: lead ? 'staff-2' : 'staff-1',
        displayName: lead ? 'Marek Nowak' : 'Anna Kowalska',
        isLead: false,
      ),
    ],
    roomNames: const ['Sala pole dance'],
    roomIds: const ['pole'],
  );
}

/// A class in three days, to change before it starts.
ScheduleEvent _future({bool lead = true}) =>
    _event(startsAt: DateTime.now().add(const Duration(days: 3)), lead: lead);

EventParticipant _participant(
  String name, {
  bool isChild = false,
  DateTime? birthDate,
  Attendance attendance = Attendance.unmarked,
}) => EventParticipant(
  reservationId: 'reservation-$name',
  customerId: 'customer-$name',
  displayName: name,
  isChild: isChild,
  birthDate: birthDate,
  bookedAt: DateTime(2026, 10, 30, 12),
  attendance: attendance,
);

void main() {
  late _FakeScheduleApi scheduleApi;
  late _FakeParticipantsApi participantsApi;
  late _FakeSubstitutionApi substitutionApi;

  setUp(() {
    scheduleApi = _FakeScheduleApi(_event());
    participantsApi = _FakeParticipantsApi([]);
    substitutionApi = _FakeSubstitutionApi();
  });

  Future<void> pumpSheet(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        // Failures stay visible instead of being retried in the background.
        retry: (_, _) => null,
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          scheduleApiProvider.overrideWithValue(scheduleApi),
          eventParticipantsApiProvider.overrideWithValue(participantsApi),
          substitutionApiProvider.overrideWithValue(substitutionApi),
          planningRoomsProvider.overrideWith((_) async => const []),
          groupChatTargetsProvider.overrideWith(
            (ref, accountId) async => GroupChatTargets(
              groups: const [],
              events: [
                EventChatTarget(
                  eventId: 'event-1',
                  title: 'Pole dance dla dzieci',
                  startsAt: scheduleApi.event.startsAt,
                  participantCount: 3,
                  conversationId: null,
                ),
              ],
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildClientTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('pl'),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    showTrainerClassSheet(context, eventId: 'event-1'),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder row(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(AttendanceRow));

  Finder toggle(String name, String label) =>
      find.descendant(of: row(name), matching: find.byTooltip(label));

  AttendanceRow attendanceRow(WidgetTester tester, String name) =>
      tester.widget<AttendanceRow>(row(name));

  testWidgets('shows the class, its staff and room in a sheet', (tester) async {
    await pumpSheet(tester);

    expect(find.byType(AppSheet), findsOneWidget);
    expect(find.text('Pole dance dla dzieci'), findsOneWidget);
    expect(find.text('Zajęcia grupowe · Pole dance'), findsOneWidget);
    expect(find.text('wtorek 3 listopada'), findsOneWidget);
    expect(find.text('18:00–19:00'), findsOneWidget);
    expect(find.text('Sala pole dance'), findsOneWidget);
    expect(find.text('Anna Kowalska'), findsOneWidget);
    expect(find.text('Marek Nowak'), findsOneWidget);
    expect(find.text('0 z 10'), findsOneWidget);
  });

  testWidgets('a consultation shows the guest without asking for '
      'attendance', (tester) async {
    scheduleApi.event = _event(
      kind: EventKind.consultation,
      guestName: 'Jan Gość',
    );
    await pumpSheet(tester);
    expect(find.textContaining('Jan Gość'), findsOneWidget);
    expect(participantsApi.calls, 0);
    expect(find.text('Uczestnicy'), findsNothing);
  });

  testWidgets('lists participants with their age on the day of the class', (
    tester,
  ) async {
    participantsApi.participants = [
      // 10 on the day of the class: the birthday is on that very day.
      _participant(
        'Zosia Ćwik',
        isChild: true,
        birthDate: DateTime(2016, 11, 3),
      ),
      // Still 21: the birthday comes the next day.
      _participant('Ola Nowak', birthDate: DateTime(2004, 11, 4)),
      _participant('Piotr Żak'),
    ];

    await pumpSheet(tester);

    expect(find.text('Uczestnicy · 3'), findsOneWidget);
    expect(find.text('3 z 10'), findsOneWidget);
    expect(find.text('Dziecko · 10 lat'), findsOneWidget);
    expect(find.text('21 lat'), findsOneWidget);
    expect(find.text('ZĆ'), findsOneWidget);
    expect(
      tester
          .widgetList<AttendanceRow>(find.byType(AttendanceRow))
          .map((row) => row.name),
      ['Zosia Ćwik', 'Ola Nowak', 'Piotr Żak'],
    );
  });

  testWidgets('a class without bookings says so', (tester) async {
    scheduleApi.event = _event(capacity: null);
    await pumpSheet(tester);

    expect(find.text('0 · bez limitu'), findsOneWidget);
    expect(
      find.text('Nikt jeszcze nie zapisał się na te zajęcia.'),
      findsOneWidget,
    );
  });

  testWidgets('a cancelled class is marked', (tester) async {
    scheduleApi.event = _event(status: EventStatus.cancelled);
    await pumpSheet(tester);
    expect(find.byType(ChangeStrip), findsOneWidget);
    expect(find.text('Odwołane'), findsOneWidget);
  });

  testWidgets('a failed participant list can be loaded again', (tester) async {
    participantsApi.fails = true;
    await pumpSheet(tester);
    expect(
      find.text('Nie udało się pobrać listy uczestników.'),
      findsOneWidget,
    );

    participantsApi
      ..fails = false
      ..participants = [_participant('Ola Nowak')];
    await tester.tap(find.text('Spróbuj ponownie'));
    await tester.pumpAndSettle();

    expect(find.text('Ola Nowak'), findsOneWidget);
    expect(participantsApi.calls, 2);
  });

  testWidgets('an event that cannot be loaded offers a retry', (tester) async {
    scheduleApi.fails = true;
    await pumpSheet(tester);
    expect(
      find.text('Nie udało się pobrać zajęć. Spróbuj ponownie.'),
      findsOne,
    );

    scheduleApi.fails = false;
    await tester.tap(find.text('Spróbuj ponownie'));
    await tester.pumpAndSettle();
    expect(find.text('Pole dance dla dzieci'), findsOneWidget);
  });

  group('attendance', () {
    testWidgets('before the class the toggles are off and say from when', (
      tester,
    ) async {
      participantsApi.participants = [_participant('Ola Nowak')];
      await pumpSheet(tester);

      expect(attendanceRow(tester, 'Ola Nowak').onChanged, isNull);
      expect(
        find.text('Obecność zaznaczysz od początku zajęć'),
        findsOneWidget,
      );
      await tester.tap(toggle('Ola Nowak', 'Oznacz obecność'));
      await tester.pumpAndSettle();
      expect(participantsApi.marks, isEmpty);
      expect(find.byKey(const Key('trainerClassComplete')), findsNothing);
    });

    testWidgets('while open each tap is saved at once', (tester) async {
      participantsApi
        ..participants = [_participant('Ola Nowak'), _participant('Piotr Żak')]
        ..open();
      await pumpSheet(tester);

      expect(find.text('Obecność możesz zmienić do 23:59'), findsOneWidget);
      expect(
        find.text('Obecni: 0 · Nieobecni: 0 · Bez oznaczenia: 2'),
        findsOne,
      );

      await tester.tap(toggle('Ola Nowak', 'Oznacz obecność'));
      await tester.pumpAndSettle();
      await tester.tap(toggle('Piotr Żak', 'Oznacz nieobecność'));
      await tester.pumpAndSettle();

      expect(participantsApi.marks, [
        {'reservation-Ola Nowak': Attendance.present},
        {'reservation-Piotr Żak': Attendance.absent},
      ]);
      expect(attendanceRow(tester, 'Ola Nowak').attendance, Attendance.present);
      expect(attendanceRow(tester, 'Piotr Żak').attendance, Attendance.absent);
      expect(
        find.text('Obecni: 1 · Nieobecni: 1 · Bez oznaczenia: 0'),
        findsOne,
      );
    });

    testWidgets('after the trainer\'s time only the studio changes it', (
      tester,
    ) async {
      participantsApi
        ..participants = [
          _participant('Ola Nowak', attendance: Attendance.present),
        ]
        ..opensAt = DateTime(2026, 11, 3, 18)
        ..closesAt = DateTime(2026, 11, 4, 7);
      await pumpSheet(tester);

      expect(find.text('Obecność zmienia teraz studio'), findsOneWidget);
      expect(attendanceRow(tester, 'Ola Nowak').onChanged, isNull);
      expect(attendanceRow(tester, 'Ola Nowak').attendance, Attendance.present);
      await tester.tap(toggle('Ola Nowak', 'Oznacz nieobecność'));
      await tester.pumpAndSettle();
      expect(participantsApi.marks, isEmpty);
      expect(find.byKey(const Key('trainerClassComplete')), findsNothing);
    });

    testWidgets('a refused mark goes back and says why', (tester) async {
      participantsApi
        ..participants = [_participant('Ola Nowak')]
        ..open()
        ..gate = Completer<void>()
        ..rejection = const AttendanceException(
          statusCode: 422,
          code: 'ATTENDANCE_CLOSED',
        );
      await pumpSheet(tester);
      expect(participantsApi.calls, 1);

      await tester.tap(toggle('Ola Nowak', 'Oznacz obecność'));
      await tester.pump();
      // Shown at once, before the server answers.
      expect(attendanceRow(tester, 'Ola Nowak').attendance, Attendance.present);

      participantsApi.gate!.complete();
      await tester.pumpAndSettle();

      expect(
        attendanceRow(tester, 'Ola Nowak').attendance,
        Attendance.unmarked,
      );
      expect(
        find.text(
          'Czas na oznaczenie obecności minął. Korekty wprowadza '
          'administrator.',
        ),
        findsOne,
      );
      // The sheet is loaded again, as it may be out of date.
      expect(participantsApi.calls, 2);
    });

    testWidgets('marking the class as held records the unmarked as present', (
      tester,
    ) async {
      participantsApi
        ..participants = [
          _participant('Ola Nowak', attendance: Attendance.absent),
          _participant('Piotr Żak'),
        ]
        ..open();
      await pumpSheet(tester);

      await tester.tap(find.byKey(const Key('trainerClassComplete')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          '1 osoba bez oznaczonej obecności zostanie oznaczona jako obecna.',
        ),
        findsOne,
      );
      await tester.tap(find.byKey(const Key('trainerClassCompleteConfirm')));
      await tester.pumpAndSettle();

      expect(participantsApi.completions, 1);
      expect(find.text('Zajęcia oznaczone jako odbyte.'), findsOne);
      expect(
        find.text('Obecni: 1 · Nieobecni: 1 · Bez oznaczenia: 0'),
        findsOne,
      );
      expect(find.byKey(const Key('trainerClassComplete')), findsNothing);
    });

    testWidgets('dismissing the confirmation keeps the class unchanged', (
      tester,
    ) async {
      participantsApi
        ..participants = [_participant('Piotr Żak')]
        ..open();
      await pumpSheet(tester);

      await tester.tap(find.byKey(const Key('trainerClassComplete')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wróć'));
      await tester.pumpAndSettle();

      expect(participantsApi.completions, 0);
      expect(find.byKey(const Key('trainerClassComplete')), findsOne);
    });
  });

  group('substitution', () {
    testWidgets('an open request shows "Szukasz zastępstwa"', (tester) async {
      scheduleApi.event = _future();
      substitutionApi.state = SubstitutionState(
        canRequest: false,
        request: _request('OPEN'),
      );
      await pumpSheet(tester);

      expect(find.byKey(const Key('substitutionStrip')), findsOneWidget);
      expect(find.text('Szukasz zastępstwa'), findsOneWidget);
      expect(find.byKey(const Key('requestSubstitution')), findsNothing);
    });

    testWidgets('a claimed request names the substitute', (tester) async {
      scheduleApi.event = _future();
      substitutionApi.state = SubstitutionState(
        canRequest: false,
        request: _request('CLAIMED', substitute: 'Beata Lis'),
      );
      await pumpSheet(tester);
      expect(
        find.text('Przejmie Beata Lis · czeka na decyzję studia'),
        findsOneWidget,
      );
    });

    testWidgets('a claimed request without a name still says so', (
      tester,
    ) async {
      scheduleApi.event = _future();
      substitutionApi.state = SubstitutionState(
        canRequest: false,
        request: _request('CLAIMED'),
      );
      await pumpSheet(tester);
      expect(
        find.text('Zgłoszono przejęcie · czeka na decyzję studia'),
        findsOneWidget,
      );
    });

    testWidgets('the request is withdrawn after confirming', (tester) async {
      scheduleApi.event = _future();
      substitutionApi.state = SubstitutionState(
        canRequest: false,
        request: _request('OPEN'),
      );
      await pumpSheet(tester);

      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('substitutionStrip')),
          matching: find.text('Wycofaj'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Wycofać zgłoszenie?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirmWithdrawSubstitution')));
      await tester.pumpAndSettle();

      expect(substitutionApi.cancelled, ['request-1']);
      expect(find.byKey(const Key('substitutionStrip')), findsNothing);
      expect(find.byKey(const Key('requestSubstitution')), findsOneWidget);
    });

    testWidgets('a substitution is asked for with an optional reason', (
      tester,
    ) async {
      scheduleApi.event = _future();
      await pumpSheet(tester);

      await tester.tap(find.byKey(const Key('requestSubstitution')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('substitutionReason')),
          matching: find.byType(TextField),
        ),
        'Wyjazd',
      );
      await tester.tap(find.byKey(const Key('sendSubstitution')));
      await tester.pumpAndSettle();

      expect(substitutionApi.created, ['Wyjazd']);
      expect(find.text('Szukasz zastępstwa'), findsOneWidget);
    });

    testWidgets('an assistant cannot ask for one', (tester) async {
      scheduleApi.event = _future(lead: false);
      await pumpSheet(tester);
      expect(find.byKey(const Key('requestSubstitution')), findsNothing);
    });
  });

  group('actions', () {
    testWidgets('the lead of a future class can add, write and move it', (
      tester,
    ) async {
      scheduleApi.event = _future();
      await pumpSheet(tester);

      expect(find.text('Dodaj klienta'), findsOneWidget);
      expect(find.text('Napisz do grupy'), findsOneWidget);
      expect(find.text('Zmień termin'), findsOneWidget);
      expect(find.text('Zgłoś zastępstwo'), findsOneWidget);

      await tester.tap(find.byKey(const Key('trainerEventEdit')));
      await tester.pumpAndSettle();
      expect(find.byType(RescheduleEventScreen), findsOneWidget);
    });

    testWidgets('"Napisz do grupy" opens the chat form on this class', (
      tester,
    ) async {
      scheduleApi.event = _future();
      await pumpSheet(tester);

      await tester.tap(find.byKey(const Key('trainerClassWriteGroup')));
      await tester.pumpAndSettle();
      final form = tester.widget<NewGroupChatScreen>(
        find.byType(NewGroupChatScreen),
      );
      expect(form.eventId, 'event-1');
      expect(
        tester
            .widgetList<TextField>(find.byType(TextField))
            .map((field) => field.controller?.text)
            .any((text) => text?.startsWith('Pole dance dla dzieci') ?? false),
        isTrue,
      );
    });

    testWidgets('an assistant cannot move the class', (tester) async {
      scheduleApi.event = _future(lead: false);
      await pumpSheet(tester);
      expect(find.byKey(const Key('trainerEventEdit')), findsNothing);
    });

    testWidgets('a past class has no actions to change it', (tester) async {
      await pumpSheet(tester);
      expect(find.byKey(const Key('trainerEventEdit')), findsNothing);
      expect(find.byKey(const Key('trainerClassAddClient')), findsNothing);
      expect(find.byKey(const Key('trainerClassWriteGroup')), findsNothing);
    });
  });
}
