import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/features/communication/data/notifications_api.dart';
import 'package:mobile/features/schedule/data/device_calendar.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';
import 'package:mobile/features/schedule/data/series_changes.dart';
import 'package:mobile/features/schedule/data/studio_trainers.dart';
import 'package:mobile/features/schedule/presentation/client/classes_bars.dart';
import 'package:mobile/features/schedule/presentation/client/calendar_strip.dart';
import 'package:mobile/features/schedule/presentation/client/class_day_list.dart';
import 'package:mobile/features/schedule/presentation/client/client_classes_screen.dart';
import 'package:mobile/features/trainings/data/group_classes_api.dart';
import 'package:mobile/features/trainings/data/personal_trainings_api.dart';
import 'package:mobile/features/trainings/presentation/group_class_details_screen.dart';
import 'package:mobile/features/trainings/presentation/widgets/group_class_widgets.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

import '../trainings/fake_group_classes_api.dart';
import '../trainings/group_class_fixtures.dart';

const _scope = (accountId: 'parent', profileId: 'self');
const _session = Session(
  accountId: 'parent',
  displayName: 'Anna Klient',
  roles: [AppRole.client],
  activeRole: AppRole.client,
  staffProfileId: null,
  profiles: [
    Profile(id: 'self', displayName: 'Anna Klient', isChild: false),
    Profile(id: 'child', displayName: 'Jan Klient', isChild: true),
  ],
  activeProfileId: 'self',
);

final _child = SessionChoice(
  role: AppRole.client,
  profile: _session.profiles[1],
);

class _Auth extends AuthController {
  @override
  AuthState build() => const Authenticated(_session);
}

class _ServiceTypesApi implements ScheduleServiceTypesApi {
  const _ServiceTypesApi(this.types);

  final List<ScheduleServiceType> types;

  @override
  Future<Map<String, ScheduleServiceType>> fetchAll() async => {
    for (final type in types) type.id: type,
  };
}

class _TrainersApi implements StudioTrainersApi {
  const _TrainersApi(this.trainers);

  final List<StudioTrainer> trainers;

  @override
  Future<List<StudioTrainer>> fetchAll() async => trainers;
}

class _FakeDeviceCalendar implements DeviceCalendar {
  final added = <DeviceCalendarEvent>[];

  @override
  Future<bool> add(DeviceCalendarEvent event) async {
    added.add(event);
    return true;
  }
}

/// A second class, by another trainer and of another type.
Map<String, dynamic> _strength() => {
  ...groupClassJson(title: 'Trening siłowy'),
  'id': 'class-2',
  'serviceTypeId': 'service-2',
  'serviceTypeName': 'Kalistenika',
  'startsAt': '2030-11-02T19:00:00Z',
  'endsAt': '2030-11-02T20:00:00Z',
  'staff': [
    {'staffId': 'staff-2', 'displayName': 'Marek Trener', 'role': 'LEAD'},
  ],
};

void main() {
  late _FakeDeviceCalendar deviceCalendar;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    deviceCalendar = _FakeDeviceCalendar();
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    FakeGroupClassesApi api, {
    List<ScheduleServiceType> serviceTypes = const [],
    List<StudioTrainer> trainers = const [],
    DateTime? now,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        authControllerProvider.overrideWith(_Auth.new),
        groupClassesApiProvider.overrideWithValue(api),
        deviceCalendarProvider.overrideWithValue(deviceCalendar),
        personalTrainingsProvider.overrideWith((ref, query) async => const []),
        scheduleServiceTypesApiProvider.overrideWithValue(
          _ServiceTypesApi(serviceTypes),
        ),
        studioTrainersApiProvider.overrideWithValue(_TrainersApi(trainers)),
        // series_change_test covers the changes strip.
        scheduleChangesProvider.overrideWith((ref, owner) => Stream.value([])),
        unreadCountProvider.overrideWith(
          (ref, scope) async => UnreadNotifications.none,
        ),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: clientSchedulePath,
      routes: [
        GoRoute(
          path: clientSchedulePath,
          builder: (_, _) => ClientClassesScreen(
            today: DateTime(2030, 11, 2),
            now: now ?? DateTime(2030, 11, 2, 22),
          ),
          routes: [
            GoRoute(
              path: clientClassDetailsSubPath,
              pageBuilder: (_, state) => AppSheetPage<GroupClassSheetResult>(
                key: state.pageKey,
                child: GroupClassDetailsScreen(
                  query: (
                    scope: switch (state.uri.queryParameters['profile']) {
                      final id? => (accountId: 'parent', profileId: id),
                      null => bookingScope(
                        container.read(authControllerProvider),
                      )!,
                    },
                    eventId: state.pathParameters['eventId']!,
                  ),
                  bookedProfileIds: state.uri.queryParameters['booked']?.split(
                    ',',
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildClientTheme(Brightness.light),
          locale: const Locale('pl'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    // A pending request keeps a progress animation alive.
    if (api.pendingSelf != null) {
      await tester.pump();
    } else {
      await tester.pumpAndSettle();
    }
    return container;
  }

  ClientTheme clientTheme(WidgetTester tester) =>
      tester.element(find.byType(CalendarStrip)).ct;

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> showAll(WidgetTester tester) =>
      tap(tester, find.text('Wszystkie'));

  Finder inSheet(Finder finder) =>
      find.descendant(of: find.byType(BottomSheet), matching: finder);

  Future<void> openFilters(WidgetTester tester, [int active = 0]) =>
      tap(tester, find.byTooltip(active == 0 ? 'Filtry' : 'Filtry ($active)'));

  Future<void> closeFilters(WidgetTester tester) =>
      tap(tester, find.byTooltip('Zamknij filtry'));

  /// Ticks [label] in the collapsible [section] of the filter sheet.
  Future<void> check(WidgetTester tester, String section, String label) async {
    await tap(tester, inSheet(find.textContaining(section)));
    await tap(tester, find.widgetWithText(AppCheckRow, label));
  }

  testWidgets('Moje lists booked classes, Wszystkie the whole offer', (
    tester,
  ) async {
    final api = FakeGroupClassesApi(data: groupClassJson(reserved: true))
      ..extraClasses.add(_strength());
    await pump(tester, api);
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('Trening siłowy'), findsNothing);
    // Two weeks of own reservations, from the Monday of today.
    expect(api.queries.first.window, (
      from: DateTime(2030, 10, 28),
      to: DateTime(2030, 11, 4),
    ));
    // Two weeks for each of the two people of the family.
    expect(api.reservationReads, 4);

    await showAll(tester);
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('Trening siłowy'), findsOneWidget);
    expect(find.text('MASZ REZERWACJĘ'), findsOneWidget);
  });

  testWidgets('the next class shows in a bar that opens it', (tester) async {
    // The fixture's class starts at 17:00 UTC; the bar shows it in the
    // phone's own time, so the test works in any time zone.
    final startsAt = DateTime.utc(2030, 11, 2, 17).toLocal();
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
      now: startsAt.subtract(const Duration(minutes: 30)),
    );
    String two(int value) => value.toString().padLeft(2, '0');
    final time = '${two(startsAt.hour)}:${two(startsAt.minute)}';
    expect(find.byType(NextClassBar), findsOneWidget);
    expect(find.text('Dziś $time · za 30 min'), findsOneWidget);
    await tap(tester, find.byType(NextClassBar));
    expect(find.byType(GroupClassDetailsScreen), findsOneWidget);
    expect(find.text('2 zajęć'), findsNothing);
  });

  testWidgets('Moje without classes points to Wszystkie', (tester) async {
    await pump(tester, FakeGroupClassesApi());
    expect(find.textContaining('W tych dniach nie masz zajęć'), findsOneWidget);
  });

  testWidgets('an empty Moje jumps to the nearest week with classes', (
    tester,
  ) async {
    final api = FakeGroupClassesApi(
      data: {
        ...groupClassJson(reserved: true),
        'startsAt': '2030-11-20T17:00:00Z',
        'endsAt': '2030-11-20T18:00:00Z',
      },
    );
    await pump(tester, api);
    expect(find.text('Pole dance'), findsNothing);

    await tap(tester, find.text('Pokaż najbliższy tydzień z zajęciami'));
    expect(find.byType(ClassEntryRow), findsOneWidget);
    // The strip moved to that week.
    expect(find.text('20'), findsWidgets);
  });

  testWidgets('the list shows the next week on request', (tester) async {
    final api = FakeGroupClassesApi(data: groupClassJson(reserved: true));
    await pump(tester, api);
    final reads = api.queries.length;
    await tap(tester, find.text('Pokaż kolejny tydzień'));
    expect(api.queries.length, greaterThan(reads));
    expect(api.queries.last.window.from, DateTime(2030, 11, 11));
  });

  /// The month name over the calendar, and how big it is.
  double monthSize(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const Key('calendar-month')))
      .style!
      .fontSize!;

  testWidgets('the calendar expands into the month and back', (tester) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    final ct = clientTheme(tester);
    // The week shows its month as a smaller label.
    expect(find.text('Listopad'), findsOneWidget);
    expect(monthSize(tester), ct.text.monthLabel.fontSize);
    expect(find.byTooltip('Poprzedni miesiąc').hitTestable(), findsNothing);

    await tap(tester, find.byIcon(Icons.expand_more));
    expect(monthSize(tester), ct.text.monthTitle.fontSize);
    expect(find.byTooltip('Poprzedni miesiąc').hitTestable(), findsOneWidget);
    await tap(tester, find.byIcon(Icons.expand_more));
    expect(monthSize(tester), ct.text.monthLabel.fontSize);
  });

  testWidgets('the month shows its year only outside this year', (
    tester,
  ) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    expect(find.text('Listopad'), findsOneWidget);
    await tap(tester, find.byIcon(Icons.expand_more));
    await tap(tester, find.byTooltip('Następny miesiąc'));
    expect(find.text('Grudzień'), findsOneWidget);
    await tap(tester, find.byTooltip('Następny miesiąc'));
    expect(find.text('Styczeń 2031'), findsOneWidget);
    for (var i = 0; i < 13; i++) {
      await tap(tester, find.byTooltip('Poprzedni miesiąc'));
    }
    expect(find.text('Grudzień 2029'), findsOneWidget);
  });

  testWidgets('the month label grows with the pull, without a jump', (
    tester,
  ) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    final ct = clientTheme(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('2').first),
    );
    await gesture.moveBy(const Offset(0, 30));
    await gesture.moveBy(const Offset(0, 100));
    await tester.pump();
    final halfway = monthSize(tester);
    expect(halfway, greaterThan(ct.text.monthLabel.fontSize!));
    expect(halfway, lessThan(ct.text.monthTitle.fontSize!));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('pulling the week down opens the month', (tester) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    await tester.drag(find.text('2').first, const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Poprzedni miesiąc').hitTestable(), findsOneWidget);
    await tester.drag(find.text('Listopad'), const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Poprzedni miesiąc').hitTestable(), findsNothing);
  });

  testWidgets('back to today is off on this week and brings the week back', (
    tester,
  ) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    VoidCallback? today() => tester
        .widget<HeaderIconButton>(find.byKey(const Key('classes-today')))
        .onPressed;
    expect(find.byTooltip('Wróć do dzisiaj'), findsOneWidget);
    expect(today(), isNull);

    await tap(tester, find.byTooltip('Następny tydzień'));
    expect(today(), isNotNull);
    expect(find.text('9'), findsOneWidget);

    await tap(tester, find.byTooltip('Wróć do dzisiaj'));
    expect(today(), isNull);
    expect(find.text('9'), findsNothing);
    expect(find.text('2'), findsWidgets);
  });

  testWidgets('back to today also folds the month', (tester) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    await tap(tester, find.byIcon(Icons.expand_more));
    await tap(tester, find.byTooltip('Następny miesiąc'));
    await tap(tester, find.byTooltip('Wróć do dzisiaj'));
    expect(find.byTooltip('Następny miesiąc').hitTestable(), findsNothing);
    expect(find.text('Listopad'), findsOneWidget);
  });

  testWidgets('sliding along the week picks the day under the finger', (
    tester,
  ) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    double size(String day) => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(CalendarStrip),
            matching: find.text(day),
          ),
        )
        .style!
        .fontSize!;
    // Saturday 2 November is selected: its number is the big one.
    expect(size('2'), greaterThan(size('31')));

    // Two days to the left, without letting go in between.
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('2').first),
    );
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(-10, 0));
      await tester.pump();
    }
    expect(size('31'), greaterThan(size('2')));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(size('31'), greaterThan(size('2')));
  });

  testWidgets('sliding starts on the touched day, not the selected one', (
    tester,
  ) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    double size(String day) => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(CalendarStrip),
            matching: find.text(day),
          ),
        )
        .style!
        .fontSize!;
    final big = size('2');
    final step = tester.getSize(find.byType(CalendarStrip)).width / 8;

    // Saturday is selected; the finger touches Thursday and slides right by
    // a day: Friday, not the day after Saturday.
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('31')),
    );
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(size('31'), big);
    await gesture.moveBy(Offset(step, 0));
    await tester.pump();
    expect(size('1'), big);

    // Small moves back and forth over one day keep it selected.
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(Offset(-step / 4, 0));
      await tester.pump();
      await gesture.moveBy(Offset(step / 4, 0));
      await tester.pump();
      expect(size('1'), big);
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(size('1'), big);
  });

  testWidgets('a waiting position shows next to the class', (tester) async {
    await pump(
      tester,
      FakeGroupClassesApi(
        data: fullClassJson(waitlistPosition: 2, waitingCount: 3),
      ),
      now: DateTime(2030, 11, 2, 8),
    );
    await showAll(tester);
    expect(find.text('lista · 2.'), findsOneWidget);
  });

  testWidgets('service and trainer filters keep only matching classes', (
    tester,
  ) async {
    final api = FakeGroupClassesApi()..extraClasses.add(_strength());
    await pump(tester, api);
    await showAll(tester);
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('Trening siłowy'), findsOneWidget);

    await openFilters(tester);
    await check(tester, 'Rodzaj zajęć', 'Kalistenika');
    await closeFilters(tester);
    expect(find.text('Pole dance'), findsNothing);
    expect(find.text('Trening siłowy'), findsOneWidget);
    expect(find.byTooltip('Filtry (1)'), findsOneWidget);

    await openFilters(tester, 1);
    await tap(tester, inSheet(find.text('Wyczyść')));
    await check(tester, 'Prowadzący', 'Anna Trener');
    await closeFilters(tester);
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('Trening siłowy'), findsNothing);
  });

  testWidgets('free places only hides full classes', (tester) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(availablePlaces: 0)),
    );
    await showAll(tester);
    await openFilters(tester);
    await tap(tester, find.text('Tylko wolne miejsca'));
    await closeFilters(tester);
    expect(find.text('Pole dance'), findsNothing);
    expect(
      find.text('Żadne zajęcia w tych dniach nie pasują do filtrów.'),
      findsOneWidget,
    );
  });

  testWidgets('level and age group filters use the service of each class', (
    tester,
  ) async {
    final api = FakeGroupClassesApi()
      ..extraClasses.add({
        ...groupClassJson(title: 'Akrobatyka dla dzieci'),
        'id': 'class-2',
        'serviceTypeId': 'service-2',
        'serviceTypeName': 'Akrobatyka',
        'startsAt': '2030-11-02T19:00:00Z',
        'endsAt': '2030-11-02T20:00:00Z',
      });
    await pump(
      tester,
      api,
      serviceTypes: const [
        ScheduleServiceType(
          category: 'GROUP_CLASS',
          id: 'service-1',
          level: 'BEGINNER',
          minAge: 16,
          maxAge: null,
        ),
        ScheduleServiceType(
          category: 'GROUP_CLASS',
          id: 'service-2',
          level: 'ADVANCED',
          minAge: 7,
          maxAge: 12,
        ),
      ],
    );
    await showAll(tester);
    await openFilters(tester);
    await check(tester, 'Poziom', 'Zaawansowany');
    await closeFilters(tester);
    expect(find.text('Pole dance'), findsNothing);
    expect(find.text('Akrobatyka dla dzieci'), findsOneWidget);

    await openFilters(tester, 1);
    await tap(tester, inSheet(find.text('Wyczyść')));
    await tap(tester, find.widgetWithText(FilterChip, 'Dorośli'));
    await closeFilters(tester);
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('Akrobatyka dla dzieci'), findsNothing);
  });

  testWidgets('pull to refresh fetches the same weeks again', (tester) async {
    final api = FakeGroupClassesApi(data: groupClassJson(reserved: true));
    await pump(tester, api);
    final windows = {for (final query in api.queries) query.window};
    final reads = api.reservationReads;

    api.data = groupClassJson(title: 'Trening po odświeżeniu', reserved: true);
    await tester.drag(find.byType(RefreshIndicator), const Offset(0, 900));
    await tester.pumpAndSettle();

    expect(api.reservationReads, greaterThan(reads));
    expect({for (final query in api.queries) query.window}, windows);
    expect(find.text('Trening po odświeżeniu'), findsOneWidget);
    expect(find.text('Pole dance'), findsNothing);
  });

  testWidgets('a failed load retries and then shows the empty list', (
    tester,
  ) async {
    final api = FakeGroupClassesApi()..fails = true;
    await pump(tester, api);
    expect(
      find.text('Nie udało się pobrać zajęć. Spróbuj ponownie.'),
      findsOneWidget,
    );
    api
      ..fails = false
      ..empty = true;
    await tap(tester, find.text('Spróbuj ponownie'));
    expect(
      find.text('Nie udało się pobrać zajęć. Spróbuj ponownie.'),
      findsNothing,
    );
    expect(find.textContaining('W tych dniach nie masz zajęć'), findsOneWidget);
  });

  testWidgets('a late answer for the parent does not replace the child', (
    tester,
  ) async {
    // Without the family view only the active profile is loaded.
    FlutterSecureStorage.setMockInitialValues({
      'show_related_profiles.parent.child': 'false',
    });
    final pending = Completer<List<GroupClass>>();
    final api = FakeGroupClassesApi()..pendingSelf = pending;
    final container = await pump(tester, api);
    container.read(authControllerProvider.notifier).choose(_child);
    await tester.pumpAndSettle();
    await showAll(tester);
    expect(find.text('Zajęcia dziecięce'), findsOneWidget);
    pending.complete([
      GroupClass.fromJson(groupClassJson(title: 'Stara odpowiedź')),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Zajęcia dziecięce'), findsOneWidget);
    expect(find.text('Stara odpowiedź'), findsNothing);
  });

  testWidgets('a class opens as a sheet; cancelling it updates Moje', (
    tester,
  ) async {
    final api = FakeGroupClassesApi(data: groupClassJson(reserved: true));
    await pump(tester, api);
    await tap(tester, find.text('Pole dance'));
    expect(find.byType(GroupClassDetailsScreen), findsOneWidget);
    final reads = api.reservationReads;

    await tap(tester, find.widgetWithText(AppButton, 'Wypisz się'));
    await tap(tester, find.widgetWithText(AppButton, 'Wypisz się').last);
    expect(api.cancellations, 1);
    await tap(tester, find.byTooltip('Zamknij'));
    expect(find.byType(GroupClassDetailsScreen), findsNothing);
    expect(api.reservationReads, greaterThan(reads));
    expect(find.text('Pole dance'), findsNothing);
  });

  testWidgets('the header opens the calendar sync', (tester) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    expect(find.byKey(const Key('calendarSyncAction')), findsOneWidget);
  });

  testWidgets('holding a booked class adds it to the phone calendar', (
    tester,
  ) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    await tester.longPress(find.text('Pole dance'));
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const Key('addEventToCalendar')));
    expect(deviceCalendar.added.single.title, 'Pole dance');
  });

  testWidgets('holding a class that is not booked offers nothing', (
    tester,
  ) async {
    await pump(tester, FakeGroupClassesApi());
    await showAll(tester);
    await tester.longPress(find.text('Pole dance'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('addEventToCalendar')), findsNothing);
  });

  testWidgets('the class sheet adds the class to the phone calendar', (
    tester,
  ) async {
    await pump(
      tester,
      FakeGroupClassesApi(data: groupClassJson(reserved: true)),
    );
    await tap(tester, find.text('Pole dance'));
    await tap(tester, find.byKey(const Key('addToCalendarButton')));
    expect(deviceCalendar.added.single.title, 'Pole dance');
  });

  testWidgets('a class cancelled by the studio leads to Wszystkie', (
    tester,
  ) async {
    final api = FakeGroupClassesApi(
      data: {...groupClassJson(reserved: true), 'status': 'CANCELLED'},
    )..extraClasses.add(_strength());
    await pump(tester, api);
    await tap(tester, find.text('Pole dance'));
    await tap(tester, find.widgetWithText(AppButton, 'Wybierz nowe zajęcia'));
    expect(find.byType(GroupClassDetailsScreen), findsNothing);
    expect(find.text('Trening siłowy'), findsOneWidget);
  });

  testWidgets('the opened class belongs to the selected profile', (
    tester,
  ) async {
    final api = FakeGroupClassesApi();
    await pump(tester, api);
    await showAll(tester);
    await tap(tester, find.text('Pole dance'));
    await tap(tester, find.widgetWithText(AppButton, 'Zapisz się'));
    expect(api.bookedQuery, (scope: _scope, eventId: 'class-1'));
  });

  testWidgets('the person filter only changes what Moje shows', (tester) async {
    final api = FakeGroupClassesApi(data: groupClassJson(reserved: true));
    final container = await pump(tester, api);
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('Zajęcia dziecięce'), findsNothing);

    await tap(tester, find.text('Jan Klient'));
    expect(find.text('Pole dance'), findsOneWidget);
    expect(find.text('Zajęcia dziecięce'), findsOneWidget);

    // One person always stays on.
    await tap(tester, find.text('Ja'));
    await tap(tester, find.text('Jan Klient'));
    expect(find.text('Zajęcia dziecięce'), findsOneWidget);
    expect(find.text('Pole dance'), findsNothing);
    expect(
      bookingScope(container.read(authControllerProvider))?.profileId,
      'self',
    );

    // The sheet acts for the child, the app stays on the parent.
    await tap(tester, find.text('Zajęcia dziecięce'));
    final sheet = tester.widget<GroupClassDetailsScreen>(
      find.byType(GroupClassDetailsScreen),
    );
    expect(sheet.query.scope, (accountId: 'parent', profileId: 'child'));
    expect(find.text('Zapisani'), findsOneWidget);
  });

  testWidgets('in Wszystkie the person filter folds away', (tester) async {
    await pump(tester, FakeGroupClassesApi());
    expect(find.text('Jan Klient').hitTestable(), findsOneWidget);
    await showAll(tester);
    expect(find.text('Jan Klient').hitTestable(), findsNothing);
    await tap(tester, find.text('Moje'));
    expect(find.text('Jan Klient').hitTestable(), findsOneWidget);
  });
}
