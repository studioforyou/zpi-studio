import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/schedule/data/class_planning_api.dart';
import 'package:mobile/features/schedule/presentation/add_class_screen.dart';
import 'package:mobile/features/schedule/presentation/widgets/plan_form.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

const _pole = PlanningServiceType(
  id: 'pole',
  name: 'Pole dance',
  defaultDurationMinutes: 75,
  maxParticipants: 10,
);

const _gym = PlanningRoom(id: 'gym', name: 'Gym', maxPeople: 12);

/// Returns [answer] for each preview and remembers the plans it got.
class _FakePlanningApi implements ClassPlanningApi {
  PlanPreview Function(ClassPlan plan) answer = _free;
  Object? previewError;
  Object? createError;
  final previews = <ClassPlan>[];
  final created = <ClassPlan>[];

  @override
  Future<List<PlanningServiceType>> fetchServiceTypes() async => [_pole];

  @override
  Future<List<PlanningRoom>> fetchRooms() async => [_gym];

  @override
  Future<PlanPreview> preview(ClassPlan plan) async {
    previews.add(plan);
    if (previewError case final error?) {
      throw error;
    }
    return answer(plan);
  }

  @override
  Future<void> create(ClassPlan plan) async {
    if (createError case final error?) {
      throw error;
    }
    created.add(plan);
  }
}

/// The occurrences of [plan] without problems, except those [blocked].
PlanPreview _free(ClassPlan plan, {Set<DateTime> blocked = const {}}) {
  final days = switch (plan) {
    OneOffClassPlan(:final startsAt) => [
      DateTime(startsAt.year, startsAt.month, startsAt.day),
    ],
    RecurringClassPlan(:final startsOn, :final endsOn, :final weekdays) => [
      for (
        var day = startsOn;
        !day.isAfter(endsOn);
        day = DateTime(day.year, day.month, day.day + 1)
      )
        if (weekdays.contains(day.weekday)) day,
    ],
  };
  final excluded = plan is RecurringClassPlan
      ? plan.excludedDates
      : const <DateTime>{};
  final occurrences = [
    for (final day in days)
      PlannedOccurrence(
        date: day,
        startsAt: DateTime(day.year, day.month, day.day, 18),
        endsAt: DateTime(day.year, day.month, day.day, 19, 15),
        excluded: excluded.contains(day),
        issues: [
          if (blocked.contains(day) && !excluded.contains(day))
            PlanIssue(
              type: IssueType.roomBusy,
              blocking: true,
              eventTitle: 'Calisthenics',
              startsAt: DateTime(day.year, day.month, day.day, 17, 30),
              endsAt: DateTime(day.year, day.month, day.day, 18, 30),
            ),
        ],
      ),
  ];
  return PlanPreview(
    occurrences: occurrences,
    warnings: const [],
    conflictCount: occurrences.where((o) => o.hasBlockingIssue).length,
  );
}

void main() {
  // A Tuesday far enough ahead.
  final day = DateTime(2030, 1, 8);
  late AddedItem? added;

  Future<_FakePlanningApi> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _FakePlanningApi();
    added = null;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Schedule')),
          routes: [
            GoRoute(
              path: 'new',
              builder: (_, _) =>
                  AddClassScreen(initialDay: day, today: DateTime(2029, 12, 1)),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [classPlanningApiProvider.overrideWithValue(api)],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildClientTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('pl'),
        ),
      ),
    );
    router.push<AddedItem>('/new').then((value) => added = value);
    await tester.pumpAndSettle();
    return api;
  }

  Future<void> choose(WidgetTester tester, String key, String option) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Future<void> waitForPreview(WidgetTester tester) async {
    await tester.pump(previewDelay);
    await tester.pumpAndSettle();
  }

  /// Opens the day field [key] and picks [date] in the month it shows.
  Future<void> pickDay(WidgetTester tester, String key, DateTime date) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerSheet), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate((w) => w is MonthDayCell && w.date == date),
    );
    await waitForPreview(tester);
  }

  VoidCallback? save(WidgetTester tester) =>
      tester.widget<AppButton>(find.byKey(const Key('addClassSave'))).onPressed;

  Future<void> fillIn(WidgetTester tester) async {
    await choose(tester, 'addClassServiceType', 'Pole dance');
    await choose(tester, 'addClassRoom', 'Gym');
    await waitForPreview(tester);
  }

  testWidgets('adds a free one-off class with the service type duration', (
    tester,
  ) async {
    final api = await pumpScreen(tester);
    expect(find.text('Nowe zajęcia'), findsOneWidget);
    expect(
      find.text('Wybierz rodzaj zajęć i salę, aby sprawdzić termin.'),
      findsOneWidget,
    );
    expect(save(tester), isNull);

    await fillIn(tester);

    expect(find.text('Gym'), findsOneWidget);
    expect(find.text('do 12 os.'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.text('75 min'), findsWidgets);
    expect(find.text('Termin jest wolny.'), findsOneWidget);
    expect(find.text('Puste pole: limit rodzaju zajęć (10)'), findsOneWidget);
    final plan = api.previews.last as OneOffClassPlan;
    expect(plan.serviceTypeId, 'pole');
    expect(plan.roomId, 'gym');
    expect(plan.capacity, isNull);
    expect(plan.startsAt, DateTime(2030, 1, 8, 18));
    expect(plan.endsAt, DateTime(2030, 1, 8, 19, 15));

    await tester.tap(find.byKey(const Key('addClassSave')));
    await tester.pumpAndSettle();

    final saved = api.created.single as OneOffClassPlan;
    expect(saved.startsAt, plan.startsAt);
    expect(saved.endsAt, plan.endsAt);
    expect(find.byType(AddClassScreen), findsNothing);
    expect(find.text('Zajęcia dodane do grafiku.'), findsOneWidget);
    // The Grafik opens on the day of the new class.
    expect(added, (day: day, eventId: null));
  });

  testWidgets('the pickers set the day, the start and the length', (
    tester,
  ) async {
    final api = await pumpScreen(tester);
    await fillIn(tester);

    await pickDay(tester, 'addClassDay', DateTime(2030, 1, 10));
    expect(find.text('czwartek, 10 stycznia 2030'), findsOneWidget);

    await tester.tap(find.byKey(const Key('addClassStartTime')));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerSheet), findsOneWidget);
    final rowHeight = ClientTheme.of(Brightness.light).pickers.wheelRowHeight;
    await tester.drag(
      find.byKey(const Key('time-picker-hours')),
      Offset(0, -rowHeight),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gotowe'));
    await waitForPreview(tester);
    expect(find.text('19:00'), findsOneWidget);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Krócej o 5 min'));
      await tester.pump();
    }
    await waitForPreview(tester);
    expect(find.text('60 min'), findsOneWidget);

    final plan = api.previews.last as OneOffClassPlan;
    expect(plan.startsAt, DateTime(2030, 1, 10, 19));
    expect(plan.endsAt, DateTime(2030, 1, 10, 20));
    expect(save(tester), isNotNull);
  });

  testWidgets('the day cannot be before today', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.byKey(const Key('addClassDay')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Poprzedni miesiąc'));
    await tester.pumpAndSettle();
    final cells = tester.widgetList<MonthDayCell>(find.byType(MonthDayCell));
    expect(
      cells.singleWhere((c) => c.date == DateTime(2029, 11, 30)).onTap,
      isNull,
    );
    expect(
      cells.singleWhere((c) => c.date == DateTime(2029, 12, 1)).onTap,
      isNotNull,
    );
  });

  testWidgets('a conflict is shown and blocks saving', (tester) async {
    final api = await pumpScreen(tester);
    api.answer = (plan) => _free(plan, blocked: {day});

    await fillIn(tester);

    expect(find.byKey(const Key('planConflict')), findsOneWidget);
    expect(
      find.text('Ten termin koliduje z innymi zajęciami lub dostępnością.'),
      findsOneWidget,
    );
    expect(find.text('Sala zajęta: Calisthenics 17:30–18:30'), findsOneWidget);
    expect(find.text('Pomiń ten termin'), findsNothing);
    expect(save(tester), isNull);

    // A change of the plan checks it again.
    api.answer = _free;
    await tester.tap(find.byTooltip('Krócej o 5 min'));
    await tester.pump();
    expect(save(tester), isNull);
    await waitForPreview(tester);

    expect(find.text('Termin jest wolny.'), findsOneWidget);
    expect(
      (api.previews.last as OneOffClassPlan).endsAt,
      DateTime(2030, 1, 8, 19, 10),
    );
    expect(save(tester), isNotNull);
  });

  testWidgets('a recurring class has Od and Do dates', (tester) async {
    final api = await pumpScreen(tester);

    await tester.tap(find.text('Cykliczne'));
    await tester.pumpAndSettle();
    expect(find.text('Od'), findsOneWidget);
    expect(find.text('Do'), findsOneWidget);
    expect(find.text('Dni tygodnia'), findsOneWidget);
    // The repetition is chosen above the dates.
    expect(
      tester.getTopLeft(find.byKey(const Key('addClassRepeat'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('addClassDay'))).dy),
    );
    // Od and Do are side by side.
    expect(
      tester.getTopLeft(find.byKey(const Key('addClassDay'))).dy,
      tester.getTopLeft(find.byKey(const Key('addClassEndsOn'))).dy,
    );
    await fillIn(tester);

    var plan = api.previews.last as RecurringClassPlan;
    expect(plan.startsOn, day);
    expect(plan.endsOn, DateTime(2030, 2, 8));

    await pickDay(tester, 'addClassEndsOn', DateTime(2030, 2, 22));
    plan = api.previews.last as RecurringClassPlan;
    expect(plan.endsOn, DateTime(2030, 2, 22));
    expect(find.text('pt., 22.02.2030'), findsOneWidget);

    await pickDay(tester, 'addClassDay', DateTime(2030, 1, 15));
    plan = api.previews.last as RecurringClassPlan;
    expect(plan.startsOn, DateTime(2030, 1, 15));
    expect(plan.endsOn, DateTime(2030, 2, 22));
    expect(find.text('Wszystkie terminy są wolne (6).'), findsOneWidget);
    expect(find.text('Dodaj zajęcia (6)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('addClassSave')));
    await tester.pumpAndSettle();
    final saved = api.created.single as RecurringClassPlan;
    expect(saved.startsOn, DateTime(2030, 1, 15));
    expect(saved.endsOn, DateTime(2030, 2, 22));
    expect(saved.startTime, const TimeOfDay(hour: 18, minute: 0));
    expect(saved.durationMinutes, 75);
    expect(added, (day: DateTime(2030, 1, 15), eventId: null));
  });

  testWidgets('a conflicting date can be left out of a recurring class', (
    tester,
  ) async {
    final api = await pumpScreen(tester);
    final busy = DateTime(2030, 1, 22);
    api.answer = (plan) => _free(plan, blocked: {busy});

    await tester.tap(find.text('Cykliczne'));
    await tester.pumpAndSettle();
    await fillIn(tester);

    final plan = api.previews.last as RecurringClassPlan;
    expect(plan.weekdays, {DateTime.tuesday});
    expect(plan.startsOn, day);
    expect(plan.endsOn, DateTime(2030, 2, 8));
    expect(
      find.text('Terminy z konfliktem: 1. Zmień termin albo pomiń te daty.'),
      findsOneWidget,
    );
    expect(save(tester), isNull);

    await tester.tap(find.text('Pomiń ten termin'));
    await waitForPreview(tester);

    expect((api.previews.last as RecurringClassPlan).excludedDates, {busy});
    expect(find.text('Wszystkie terminy są wolne (4).'), findsOneWidget);
    expect(find.text('Pominięte'), findsOneWidget);
    expect(find.text('Dodaj zajęcia (4)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('addClassWeekday4')));
    await waitForPreview(tester);

    // Another plan starts without left-out dates.
    final changed = api.previews.last as RecurringClassPlan;
    expect(changed.weekdays, {DateTime.tuesday, DateTime.thursday});
    expect(changed.excludedDates, isEmpty);

    // No weekday leaves nothing to check.
    await tester.tap(find.byKey(const Key('addClassWeekday2')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('addClassWeekday4')));
    await waitForPreview(tester);
    expect(find.text('Wybierz co najmniej jeden dzień.'), findsOneWidget);
    expect(save(tester), isNull);
  });

  testWidgets('explains a plan the studio does not allow', (tester) async {
    final api = await pumpScreen(tester);
    api.previewError = const PlanRejectedException(
      statusCode: 422,
      message: 'The service may not use this room.',
      code: 'SERVICE_NOT_ALLOWED_IN_ROOM',
    );

    await fillIn(tester);

    expect(
      find.text('Te zajęcia nie mogą odbywać się w wybranej sali.'),
      findsOneWidget,
    );
    expect(save(tester), isNull);

    api.previewError = null;
    await tester.tap(find.text('Spróbuj ponownie'));
    await waitForPreview(tester);
    expect(find.text('Termin jest wolny.'), findsOneWidget);
  });

  testWidgets('a time taken while saving shows the new conflicts', (
    tester,
  ) async {
    final api = await pumpScreen(tester);
    await fillIn(tester);

    api
      ..createError = const PlanRejectedException(
        statusCode: 409,
        message: 'Taken',
        code: 'RESOURCE_CAPACITY_EXCEEDED',
      )
      ..answer = (plan) => _free(plan, blocked: {day});
    await tester.tap(find.byKey(const Key('addClassSave')));
    await waitForPreview(tester);

    expect(api.created, isEmpty);
    expect(find.byType(AddClassScreen), findsOneWidget);
    expect(
      find.text(
        'Termin został w międzyczasie zajęty. Sprawdź konflikty poniżej.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sala zajęta: Calisthenics 17:30–18:30'), findsOneWidget);
    expect(added, isNull);
  });

  testWidgets('rejects an invalid capacity', (tester) async {
    final api = await pumpScreen(tester);
    await fillIn(tester);
    final checked = api.previews.length;

    await tester.enterText(find.byKey(const Key('addClassCapacity')), '0');
    await waitForPreview(tester);
    expect(find.text('Podaj liczbę większą od zera.'), findsOneWidget);
    expect(api.previews.length, checked);
    expect(save(tester), isNull);

    await tester.enterText(find.byKey(const Key('addClassCapacity')), '8');
    await waitForPreview(tester);
    expect((api.previews.last as OneOffClassPlan).capacity, 8);
  });
}
