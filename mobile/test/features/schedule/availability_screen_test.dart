import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';
import 'package:mobile/features/schedule/data/series_changes.dart';
import 'package:mobile/app/app.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_repository.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/network/dio_provider.dart';
import 'package:mobile/features/accounts/data/staff_profile_api.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/schedule/data/availability_api.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';
import 'package:mobile/features/schedule/data/time_off_api.dart';
import 'package:mobile/features/schedule/presentation/availability_screen.dart';
import 'package:mobile/features/schedule/presentation/time_off_list_screen.dart';
import 'package:mobile/features/schedule/presentation/time_off_widgets.dart';

const _session = Session(
  accountId: 'account-1',
  displayName: 'Anna Nowak',
  roles: [AppRole.trainer],
  activeRole: AppRole.trainer,
  staffProfileId: 'staff-1',
  profiles: [],
  activeProfileId: null,
);

class _SignedInRepository implements AuthRepository {
  @override
  Future<Session?> restore() async => _session;

  @override
  Future<Session> login({
    required String email,
    required String password,
  }) async => _session;

  @override
  Future<void> logout() async {}

  @override
  Future<void> sendPasswordReset(String email) async {}
}

/// A Wednesday: Monday and Tuesday of the week are already past.
final _today = DateTime(2030, 11, 6);
final _now = DateTime(2030, 11, 6, 10);

/// Local times without an offset keep the tests independent of the time zone.
Map<String, dynamic> _timeOff(
  String id,
  String status,
  String startsAt,
  String endsAt, {
  String kind = 'VACATION',
  String? reason,
  String? decisionNote,
}) => {
  'id': id,
  'staffId': 'account-1',
  'kind': kind,
  'status': status,
  'startsAt': startsAt,
  'endsAt': endsAt,
  'reason': reason,
  'requestedAt': '2030-11-01T09:00:00',
  'decidedAt': status == 'REQUESTED' ? null : '2030-11-02T12:00:00',
  'decisionNote': decisionNote,
  'decidedByName': status == 'REQUESTED' ? null : 'Beata Lis',
};

/// Whole Thursday and Friday off, a waiting request next Wednesday evening and
/// a rejected week later on.
List<Map<String, dynamic>> _someTimeOff() => [
  _timeOff(
    'off-approved',
    'APPROVED',
    '2030-11-07T00:00:00',
    '2030-11-09T00:00:00',
    reason: 'Wyjazd rodzinny',
  ),
  _timeOff(
    'off-requested',
    'REQUESTED',
    '2030-11-13T17:00:00',
    '2030-11-13T19:00:00',
    kind: 'UNAVAILABLE',
    reason: 'Szkolenie',
  ),
  _timeOff(
    'off-rejected',
    'REJECTED',
    '2030-11-25T00:00:00',
    '2030-11-30T00:00:00',
    decisionNote: 'Brak zastępstwa',
  ),
];

Map<String, dynamic> _weekly(
  String id,
  int weekday,
  String start,
  String end, {
  String? validTo,
}) => {
  'id': id,
  'type': 'WEEKLY',
  'weekday': weekday,
  'date': null,
  'startTime': start,
  'endTime': end,
  'validFrom': '2026-01-05',
  'validTo': validTo,
};

Map<String, dynamic> _oneOff(
  String id,
  String date,
  int weekday,
  String start,
  String end,
) => {
  'id': id,
  'type': 'ONE_OFF',
  'weekday': weekday,
  'date': date,
  'startTime': start,
  'endTime': end,
  'validFrom': date,
  'validTo': date,
};

typedef _Request = ({
  String method,
  String path,
  Map<String, dynamic> query,
  Object? data,
});

/// Keeps the trainer's slots in memory and records every change request.
class _AvailabilityAdapter implements HttpClientAdapter {
  int listStatus = 200;
  int changeStatus = 200;
  int listCount = 0;
  final requests = <_Request>[];
  final timeOffRequests = <_Request>[];
  List<Map<String, dynamic>> timeOff = [];
  List<Map<String, dynamic>> coverLessons = [];
  List<Map<String, dynamic>> slots = [
    _weekly('slot-mon', 1, '08:00', '10:00'),
    _weekly('slot-thu', 4, '17:00', '21:00'),
    _weekly('slot-fri', 5, '08:00', '10:00', validTo: '2030-11-15'),
    _oneOff('slot-day', '2030-11-09', 6, '09:00', '12:00'),
  ];

  ResponseBody _json(Object body, int status) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // The trainer shell opens on the schedule tab.
    if (options.path == ownScheduleEventsPath ||
        options.path == scheduleServiceTypesPath ||
        options.path.startsWith('/api/v1/me/substitution-')) {
      return _json({'items': []}, 200);
    }
    // The unread badge on the messages tab.
    if (options.path.startsWith('/api/v1/me/notifications')) {
      return _json({'count': 0}, 200);
    }
    if (options.path == staffProfilePath) {
      return _json({
        'id': 'staff-1',
        'firstName': 'Anna',
        'lastName': 'Nowak',
        'phone': null,
      }, 200);
    }
    if (options.path.startsWith(ownTimeOffPath)) {
      return _timeOffResponse(options);
    }
    if (options.method == 'GET') {
      listCount++;
      return listStatus == 200
          ? _json({'items': slots}, 200)
          : _json({'code': 'INTERNAL_ERROR'}, listStatus);
    }
    requests.add((
      method: options.method,
      path: options.path,
      query: options.queryParameters,
      data: options.data,
    ));
    if (changeStatus != 200) {
      return _json({'code': 'AVAILABILITY_OVERLAP'}, changeStatus);
    }
    final data = options.data as Map<String, dynamic>?;
    switch (options.method) {
      case 'POST':
        final added = [
          for (final weekday in (data!['weekdays'] as List?) ?? const [])
            _weekly(
              'slot-new-$weekday',
              weekday as int,
              data['startTime'] as String,
              data['endTime'] as String,
            ),
        ];
        slots = [...slots, ...added];
        return _json({'items': added}, 201);
      case 'DELETE':
        if (options.queryParameters.isEmpty) {
          slots = [
            for (final slot in slots)
              if (!options.path.endsWith('/${slot['id']}')) slot,
          ];
        }
        return ResponseBody.fromString('', 204);
      default:
        return _json(slots.first, 200);
    }
  }

  ResponseBody _timeOffResponse(RequestOptions options) {
    if (options.method == 'GET' &&
        (options.path.endsWith('/substitution-options') ||
            options.path.endsWith('/substitutions'))) {
      return _json({
        'timeOffId': null,
        'version': 0,
        'status': 'REQUESTED',
        'items': coverLessons,
      }, 200);
    }
    if (options.method == 'GET') {
      return _json({'items': timeOff}, 200);
    }
    timeOffRequests.add((
      method: options.method,
      path: options.path,
      query: options.queryParameters,
      data: options.data,
    ));
    final data = options.data as Map<String, dynamic>?;
    if (options.path == ownTimeOffPath) {
      final created = _timeOff(
        'off-new',
        'REQUESTED',
        data!['startsAt'] as String,
        data['endsAt'] as String,
        kind: data['kind'] as String,
      );
      timeOff = [...timeOff, created];
      return _json(created, 201);
    }
    final id = options.path.split('/')[5];
    final index = timeOff.indexWhere((entry) => entry['id'] == id);
    final changed = options.path.endsWith('/cancel')
        ? {...timeOff[index], 'status': 'CANCELLED'}
        : {...timeOff[index], ...data!};
    timeOff = [...timeOff]..[index] = changed;
    return _json(changed, 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _AvailabilityAdapter adapter;
  late Dio dio;

  setUp(() {
    adapter = _AvailabilityAdapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() => dio.close(force: true));

  Future<void> openAvailability(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_SignedInRepository()),
          dioProvider.overrideWithValue(dio),
          // The schedule tab's number asks for changes; series_change_test covers it.
          scheduleChangesProvider.overrideWith(
            (ref, owner) => Stream.value([]),
          ),
          availabilityTodayProvider.overrideWithValue(_today),
          availabilityNowProvider.overrideWithValue(_now),
          unreadMessagesProvider.overrideWith(
            (ref, accountId) => Stream.value(0),
          ),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppNavBar),
        matching: find.text('Profil'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dyspozycyjność'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dyspozycyjność'));
    await tester.pumpAndSettle();
  }

  Finder bar(String id, String date) =>
      find.byKey(Key('availability-bar-$id-$date'));

  Finder inSheet(Finder finder) => find.descendant(
    of: find.byType(AvailabilityEditorSheet),
    matching: finder,
  );

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    // Sheets in the app theme can be taller than the test screen.
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openNewHours(WidgetTester tester) async {
    await tapAndSettle(tester, find.byTooltip('Dodaj'));
    await tapAndSettle(tester, find.text('Godziny dostępności'));
  }

  Finder timeOffBlock(String id, String date) =>
      find.byKey(Key('time-off-$id-$date'));

  testWidgets('shows a week of hours and follows their period', (tester) async {
    await openAvailability(tester);

    expect(find.byType(AvailabilityScreen), findsOneWidget);
    expect(find.text('4.11 – 10.11'), findsOneWidget);
    expect(find.text('Co tydzień'), findsOneWidget);
    expect(find.text('Tylko ten tydzień'), findsOneWidget);
    // Monday is already past.
    expect(bar('slot-mon', '2030-11-04'), findsNothing);
    expect(bar('slot-thu', '2030-11-07'), findsOneWidget);
    expect(bar('slot-fri', '2030-11-08'), findsOneWidget);
    expect(bar('slot-day', '2030-11-09'), findsOneWidget);
    final previous = find.widgetWithIcon(IconButton, Icons.chevron_left);
    expect(tester.widget<IconButton>(previous).onPressed, isNull);

    await tapAndSettle(tester, find.byTooltip('Następny tydzień'));
    expect(find.text('11.11 – 17.11'), findsOneWidget);
    expect(bar('slot-mon', '2030-11-11'), findsOneWidget);
    expect(bar('slot-fri', '2030-11-15'), findsOneWidget);
    expect(bar('slot-day', '2030-11-16'), findsNothing);

    // The Friday hours end on 15.11.
    await tapAndSettle(tester, find.byTooltip('Następny tydzień'));
    expect(bar('slot-thu', '2030-11-21'), findsOneWidget);
    expect(bar('slot-fri', '2030-11-22'), findsNothing);

    await tapAndSettle(tester, find.byTooltip('Poprzedni tydzień'));
    expect(find.text('11.11 – 17.11'), findsOneWidget);
  });

  testWidgets('a tapped bar shows its hours and actions until tapped again', (
    tester,
  ) async {
    await openAvailability(tester);
    expect(find.byTooltip('Usuń'), findsNothing);

    await tapAndSettle(tester, bar('slot-thu', '2030-11-07'));
    expect(find.text('17:00–21:00'), findsOneWidget);
    expect(find.byTooltip('Usuń'), findsOneWidget);
    expect(find.byTooltip('Zmień godziny'), findsOneWidget);

    await tapAndSettle(tester, bar('slot-thu', '2030-11-07'));
    expect(find.text('17:00–21:00'), findsNothing);
    expect(find.byTooltip('Usuń'), findsNothing);
  });

  testWidgets('adds weekly hours on the chosen days', (tester) async {
    await openAvailability(tester);
    await openNewHours(tester);

    expect(find.text('Nowe godziny'), findsOneWidget);
    expect(find.text('Bez daty końcowej'), findsOneWidget);
    await tapAndSettle(tester, find.text('Zapisz'));
    expect(find.text('Wybierz co najmniej jeden dzień.'), findsOneWidget);
    expect(adapter.requests, isEmpty);

    await tapAndSettle(tester, inSheet(find.text('Pn')));
    await tapAndSettle(tester, inSheet(find.text('Śr')));
    await tapAndSettle(tester, find.text('Zapisz'));

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.path, myAvailabilityPath);
    expect(adapter.requests.single.data, {
      'weekdays': [1, 3],
      'startTime': '16:00',
      'endTime': '20:00',
      'validTo': null,
    });
    expect(adapter.listCount, 2);
    expect(find.byType(AvailabilityEditorSheet), findsNothing);
    expect(find.text('Dyspozycyjność została zapisana.'), findsOneWidget);
    expect(bar('slot-new-3', '2030-11-06'), findsOneWidget);
  });

  testWidgets('adds hours on days of the shown week only', (tester) async {
    await openAvailability(tester);
    await openNewHours(tester);
    await tapAndSettle(tester, find.text('Ten tydzień'));

    expect(find.text('Nowe godziny: 4.11 – 10.11'), findsOneWidget);
    expect(find.text('Obowiązuje do'), findsNothing);
    // Monday and Tuesday are past and cannot be chosen.
    await tapAndSettle(tester, inSheet(find.text('Pn')));
    await tapAndSettle(tester, inSheet(find.text('So')));
    await tapAndSettle(tester, inSheet(find.text('Nd')));
    await tapAndSettle(tester, find.text('Zapisz'));

    expect(adapter.requests.single.data, {
      'dates': ['2030-11-09', '2030-11-10'],
      'startTime': '16:00',
      'endTime': '20:00',
    });
  });

  testWidgets('keeps the sheet open with a message when hours overlap', (
    tester,
  ) async {
    adapter.changeStatus = 409;
    await openAvailability(tester);
    await openNewHours(tester);
    await tapAndSettle(tester, inSheet(find.text('Cz')));
    await tapAndSettle(tester, find.text('Zapisz'));

    expect(find.byType(AvailabilityEditorSheet), findsOneWidget);
    expect(
      find.text('Te godziny nachodzą na inne godziny tego dnia.'),
      findsOneWidget,
    );
    expect(adapter.listCount, 1);
  });

  testWidgets('changes weekly hours on one day or every week', (tester) async {
    await openAvailability(tester);
    await tapAndSettle(tester, bar('slot-thu', '2030-11-07'));
    await tapAndSettle(tester, find.byTooltip('Zmień godziny'));

    expect(inSheet(find.text('Zmień godziny')), findsOneWidget);
    expect(find.text('Bez daty końcowej'), findsOneWidget);
    await tapAndSettle(tester, find.text('Ten tydzień'));
    await tapAndSettle(tester, find.text('Zapisz'));
    expect(adapter.requests.last.method, 'PATCH');
    expect(adapter.requests.last.path, '$myAvailabilityPath/slot-thu');
    expect(adapter.requests.last.query, {'date': '2030-11-07'});
    expect(adapter.requests.last.data, {
      'startTime': '17:00',
      'endTime': '21:00',
    });

    await tapAndSettle(tester, bar('slot-fri', '2030-11-08'));
    await tapAndSettle(tester, find.byTooltip('Zmień godziny'));
    expect(find.text('15 listopada 2030'), findsOneWidget);
    await tapAndSettle(tester, find.byTooltip('Usuń datę końcową'));
    await tapAndSettle(tester, find.text('Zapisz'));
    expect(adapter.requests.last.path, '$myAvailabilityPath/slot-fri');
    expect(adapter.requests.last.query, isEmpty);
    expect(adapter.requests.last.data, {
      'startTime': '08:00',
      'endTime': '10:00',
      'validTo': null,
    });
  });

  testWidgets('a single day can be made to repeat every week', (tester) async {
    await openAvailability(tester);
    await tapAndSettle(tester, bar('slot-day', '2030-11-09'));
    await tapAndSettle(tester, find.byTooltip('Zmień godziny'));

    expect(find.text('Obowiązuje do'), findsNothing);
    await tapAndSettle(tester, find.text('Każdy tydzień'));
    expect(find.text('Obowiązuje do'), findsOneWidget);
    await tapAndSettle(tester, find.text('Zapisz'));
    expect(adapter.requests.single.query, isEmpty);
    expect(adapter.requests.single.data, {
      'startTime': '09:00',
      'endTime': '12:00',
      'validTo': null,
    });
  });

  testWidgets('removes hours on one day or every week', (tester) async {
    await openAvailability(tester);
    await tapAndSettle(tester, bar('slot-thu', '2030-11-07'));
    await tapAndSettle(tester, find.byTooltip('Usuń'));

    expect(find.text('Usunąć dyspozycyjność?'), findsOneWidget);
    expect(find.text('Każdy czwartek'), findsOneWidget);
    await tapAndSettle(tester, find.text('Ten dzień'));
    expect(adapter.requests.last.method, 'DELETE');
    expect(adapter.requests.last.path, '$myAvailabilityPath/slot-thu');
    expect(adapter.requests.last.query, {'date': '2030-11-07'});
    expect(find.text('Godziny zostały usunięte.'), findsOneWidget);

    await tapAndSettle(tester, bar('slot-fri', '2030-11-08'));
    await tapAndSettle(tester, find.byTooltip('Usuń'));
    await tapAndSettle(tester, find.text('Każdy piątek'));
    expect(adapter.requests.last.path, '$myAvailabilityPath/slot-fri');
    expect(adapter.requests.last.query, isEmpty);
    expect(bar('slot-fri', '2030-11-08'), findsNothing);

    await tapAndSettle(tester, bar('slot-day', '2030-11-09'));
    await tapAndSettle(tester, find.byTooltip('Usuń'));
    expect(find.textContaining('Każd'), findsNothing);
    await tapAndSettle(tester, find.text('Anuluj'));
    expect(adapter.requests, hasLength(2));
  });

  testWidgets('a failed load offers retry', (tester) async {
    adapter.listStatus = 500;
    await openAvailability(tester);
    expect(find.text('Nie udało się pobrać dyspozycyjności.'), findsOneWidget);

    adapter.listStatus = 200;
    await tapAndSettle(tester, find.text('Spróbuj ponownie'));
    expect(bar('slot-thu', '2030-11-07'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openAvailability(tester);
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Dodaj').hitTestable(), findsOneWidget);

    final thursday = bar('slot-thu', '2030-11-07');
    await tester.ensureVisible(thursday);
    await tester.pumpAndSettle();
    await tapAndSettle(tester, thursday);
    await tapAndSettle(tester, find.byTooltip('Zmień godziny'));
    await tester.ensureVisible(find.text('Zapisz'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Zapisz').hitTestable(), findsOneWidget);
  });

  testWidgets('shows time off over the hours and cancels it', (tester) async {
    adapter.timeOff = _someTimeOff();
    await openAvailability(tester);

    // The legend explains only the time off of the shown week.
    expect(find.text('Urlop'), findsOneWidget);
    expect(find.text('Czeka na decyzję'), findsNothing);
    expect(timeOffBlock('off-approved', '2030-11-07'), findsOneWidget);
    expect(timeOffBlock('off-approved', '2030-11-08'), findsOneWidget);
    expect(timeOffBlock('off-approved', '2030-11-09'), findsNothing);

    await tapAndSettle(tester, timeOffBlock('off-approved', '2030-11-07'));
    final details = find.byType(TimeOffDetailsSheet);
    expect(details, findsOneWidget);
    expect(
      find.descendant(of: details, matching: find.text('Zatwierdzony')),
      findsOneWidget,
    );
    expect(find.text('Wyjazd rodzinny'), findsOneWidget);
    expect(find.text('Edytuj'), findsNothing);

    await tapAndSettle(tester, find.text('Anuluj urlop'));
    expect(find.text('Anulować urlop?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Anuluj urlop').last);

    expect(adapter.timeOffRequests.single.method, 'POST');
    expect(
      adapter.timeOffRequests.single.path,
      '$ownTimeOffPath/off-approved/cancel',
    );
    expect(find.text('Urlop został anulowany.'), findsOneWidget);
    expect(timeOffBlock('off-approved', '2030-11-07'), findsNothing);
    expect(bar('slot-thu', '2030-11-07'), findsOneWidget);
  });

  testWidgets('requests time off from the add button', (tester) async {
    await openAvailability(tester);
    await tapAndSettle(tester, find.byTooltip('Dodaj'));
    await tapAndSettle(tester, find.text('Urlop lub niedostępność'));

    expect(find.byType(TimeOffEditorSheet), findsOneWidget);
    expect(
      find.text('W tym terminie nie ma zajęć do przekazania.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Zwolnienie'));
    await tapAndSettle(tester, find.text('Wyślij wniosek'));

    expect(adapter.timeOffRequests.single.method, 'POST');
    expect(adapter.timeOffRequests.single.data, {
      'kind': 'SICK_LEAVE',
      'startsAt': DateTime(2030, 11, 6).toUtc().toIso8601String(),
      'endsAt': DateTime(2030, 11, 7).toUtc().toIso8601String(),
      'reason': null,
      'substitutionEventIds': <String>[],
    });
    expect(find.byType(TimeOffEditorSheet), findsNothing);
    expect(find.text('Wniosek został wysłany do studia.'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets(
    'selects all cover sessions by default and sends only checked ones',
    (tester) async {
      adapter.coverLessons = [
        for (var i = 1; i <= 3; i++)
          {
            'eventId': 'event-$i',
            'title': 'Trening personalny',
            'rooms': 'Sala A',
            'startsAt': '2030-11-06T${11 + i}:00:00',
            'endsAt': '2030-11-06T${12 + i}:00:00',
            'selectable': i != 3,
            'selected': true,
            'status': i == 3 ? 'OPEN' : 'NOT_REQUESTED',
          },
      ];
      await openAvailability(tester);
      await tapAndSettle(tester, find.byTooltip('Dodaj'));
      await tapAndSettle(tester, find.text('Urlop lub niedostępność'));
      // Own classes of the period, with the one already offered locked.
      expect(find.text('Trening personalny · Sala A'), findsNWidgets(2));
      expect(
        find.text(
          'Trening personalny · Sala A\nZastępstwo zgłoszone wcześniej',
        ),
        findsOneWidget,
      );
      final checkboxes = find.byType(AppCheckRow);
      expect(tester.widgetList<AppCheckRow>(checkboxes).map((c) => c.value), [
        true,
        true,
        false,
      ]);
      expect(tester.widget<AppCheckRow>(checkboxes.at(2)).onChanged, isNull);
      await tester.ensureVisible(find.text('Odznacz wszystkie'));
      await tapAndSettle(tester, find.text('Odznacz wszystkie'));
      expect(
        tester
            .widgetList<AppCheckRow>(checkboxes)
            .every((c) => c.value == false),
        isTrue,
      );
      await tapAndSettle(tester, find.text('Zaznacz wszystkie'));
      await tester.ensureVisible(checkboxes.at(1));
      await tapAndSettle(tester, checkboxes.at(1));
      await tester.ensureVisible(find.text('Wyślij wniosek'));
      await tapAndSettle(tester, find.text('Wyślij wniosek'));
      expect(
        (adapter.timeOffRequests.single.data as Map)['substitutionEventIds'],
        ['event-1'],
      );
    },
  );

  testWidgets('changes a request that waits for a decision', (tester) async {
    adapter.timeOff = _someTimeOff();
    await openAvailability(tester);
    await tapAndSettle(tester, find.byTooltip('Następny tydzień'));
    await tapAndSettle(tester, timeOffBlock('off-requested', '2030-11-13'));

    expect(find.text('Szkolenie'), findsOneWidget);
    await tapAndSettle(tester, find.text('Edytuj'));
    expect(find.text('Zapisz zmiany'), findsOneWidget);
    await tapAndSettle(
      tester,
      find.descendant(
        of: find.byType(TimeOffEditorSheet),
        matching: find.text('Urlop'),
      ),
    );
    await tapAndSettle(tester, find.text('Zapisz zmiany'));

    expect(adapter.timeOffRequests.single.method, 'PATCH');
    expect(
      adapter.timeOffRequests.single.path,
      '$ownTimeOffPath/off-requested',
    );
    expect(adapter.timeOffRequests.single.data, {
      'kind': 'VACATION',
      'startsAt': DateTime(2030, 11, 13, 17).toUtc().toIso8601String(),
      'endsAt': DateTime(2030, 11, 13, 19).toUtc().toIso8601String(),
      'reason': 'Szkolenie',
      'substitutionEventIds': <String>[],
      'version': 0,
    });
    expect(find.text('Wniosek został zmieniony.'), findsOneWidget);
  });

  testWidgets('lists own time off and opens the week of a request', (
    tester,
  ) async {
    adapter.timeOff = _someTimeOff();
    await openAvailability(tester);
    await tapAndSettle(tester, find.text('Moje urlopy'));

    expect(find.byType(TimeOffListScreen), findsOneWidget);
    expect(find.text('CZEKA NA DECYZJĘ'), findsOneWidget);
    expect(find.text('NADCHODZĄCE'), findsOneWidget);
    expect(find.text('MINIONE I ODRZUCONE'), findsOneWidget);
    // Each request shows its status as a dot.
    expect(find.byType(StatusDot), findsNWidgets(3));
    expect(find.text('Czeka'), findsOneWidget);
    expect(find.text('Odrzucony'), findsOneWidget);
    expect(find.text('Notatka studia: Brak zastępstwa'), findsOneWidget);

    // A rejected request has no week to show.
    await tapAndSettle(
      tester,
      find.byKey(const Key('time-off-card-off-rejected')),
    );
    expect(find.byType(TimeOffListScreen), findsOneWidget);

    await tapAndSettle(
      tester,
      find.byKey(const Key('time-off-card-off-requested')),
    );
    expect(find.byType(TimeOffListScreen), findsNothing);
    expect(find.text('11.11 – 17.11'), findsOneWidget);
    expect(timeOffBlock('off-requested', '2030-11-13'), findsOneWidget);
  });

  testWidgets('draws weekly hours full and the rest hatched', (tester) async {
    adapter.timeOff = _someTimeOff();
    await openAvailability(tester);

    HatchPainter? hatchIn(Finder finder) {
      final paints = tester.widgetList<CustomPaint>(
        find.descendant(of: finder, matching: find.byType(CustomPaint)),
      );
      return paints
          .map((paint) => paint.painter)
          .whereType<HatchPainter>()
          .firstOrNull;
    }

    // Weekly hours are a full bar, a single day is hatched with an outline.
    expect(hatchIn(bar('slot-thu', '2030-11-07')), isNull);
    final single = hatchIn(bar('slot-day', '2030-11-09'))!;
    expect(single.outline, isNotNull);
    expect(single.fill, isNull);
    expect(single.color, single.outline);

    // Approved time off is grey hatching without fill.
    final approved = hatchIn(timeOffBlock('off-approved', '2030-11-07'))!;
    expect(approved.fill, isNull);
    expect(approved.outline, isNull);
    expect(approved.color, isNot(single.color));

    // A request waiting for a decision is hatched orange on an orange tint,
    // and the legend explains it.
    expect(find.text('Czeka na decyzję'), findsNothing);
    await tapAndSettle(tester, find.byTooltip('Następny tydzień'));
    final pending = hatchIn(timeOffBlock('off-requested', '2030-11-13'))!;
    expect(pending.fill, isNotNull);
    expect(pending.color.a, closeTo(0.22, 0.01));
    expect(find.text('Czeka na decyzję'), findsOneWidget);
  });

  testWidgets('hours and dates come from the picker sheets', (tester) async {
    await openAvailability(tester);
    await openNewHours(tester);
    await tapAndSettle(tester, inSheet(find.text('Pt')));

    await tapAndSettle(tester, find.byKey(const Key('availability-start')));
    expect(find.byType(TimePickerSheet), findsOneWidget);
    tester
        .widget<TimePickerSheet>(find.byType(TimePickerSheet))
        .onConfirmed(const TimeOfDay(hour: 7, minute: 30));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerSheet), findsNothing);
    expect(inSheet(find.text('07:30')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('availability-valid-to')));
    expect(find.byType(DatePickerSheet), findsOneWidget);
    tester
        .widget<DatePickerSheet>(find.byType(DatePickerSheet))
        .onPicked(DateTime(2030, 12, 31));
    await tester.pumpAndSettle();
    expect(find.text('31 grudnia 2030'), findsOneWidget);

    await tapAndSettle(tester, find.text('Zapisz'));
    expect(adapter.requests.single.data, {
      'weekdays': [5],
      'startTime': '07:30',
      'endTime': '20:00',
      'validTo': '2030-12-31',
    });
  });

  testWidgets('requests part of a day with the picker sheets', (tester) async {
    await openAvailability(tester);
    await tapAndSettle(tester, find.byTooltip('Dodaj'));
    await tapAndSettle(tester, find.text('Urlop lub niedostępność'));
    await tapAndSettle(tester, find.text('Część dnia'));

    await tapAndSettle(tester, find.byKey(const Key('time-off-day')));
    tester
        .widget<DatePickerSheet>(find.byType(DatePickerSheet))
        .onPicked(DateTime(2030, 11, 8));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.byKey(const Key('time-off-end')));
    tester
        .widget<TimePickerSheet>(find.byType(TimePickerSheet))
        .onConfirmed(const TimeOfDay(hour: 14, minute: 0));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text('Wyślij wniosek'));

    expect(adapter.timeOffRequests.single.data, {
      'kind': 'VACATION',
      'startsAt': DateTime(2030, 11, 8, 8).toUtc().toIso8601String(),
      'endsAt': DateTime(2030, 11, 8, 14).toUtc().toIso8601String(),
      'reason': null,
      'substitutionEventIds': <String>[],
    });
  });

  test('parses slots and tells the days they apply on', () {
    final weekly = AvailabilitySlot.fromJson(
      _weekly('id', 3, '06:30', '09:05', validTo: '2030-02-13'),
    );
    expect(weekly.isWeekly, isTrue);
    expect(weekly.start, const TimeOfDay(hour: 6, minute: 30));
    expect(formatTime(weekly.end), '09:05');
    expect(formatDate(weekly.validFrom), '2026-01-05');
    expect(weekly.appliesOn(DateTime(2030, 2, 13)), isTrue);
    expect(weekly.appliesOn(DateTime(2030, 2, 14)), isFalse);
    expect(weekly.appliesOn(DateTime(2030, 2, 20)), isFalse);
    expect(weekly.appliesOn(DateTime(2025, 12, 31)), isFalse);

    final day = AvailabilitySlot.fromJson(
      _oneOff('id', '2030-11-09', 6, '09:00', '12:00'),
    );
    expect(day.isWeekly, isFalse);
    expect(day.appliesOn(DateTime(2030, 11, 9)), isTrue);
    expect(day.appliesOn(DateTime(2030, 11, 16)), isFalse);
    expect(weekRange(mondayOf(DateTime(2030, 11, 9))), '4.11 – 10.11');
  });
}
