import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/presentation/new_client_account_screen.dart';
import 'package:mobile/features/trainings/presentation/new_cooperation_screen.dart';
import 'package:mobile/features/trainings/presentation/trainees_screen.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_pass_line.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

const _session = Session(
  accountId: 'trainer-account',
  displayName: 'Marek Nowak',
  roles: [AppRole.trainer],
  activeRole: AppRole.trainer,
  staffProfileId: 'staff-1',
  profiles: [],
  activeProfileId: null,
  permissions: {Session.customerAccountCreate},
);

class _SignedInAuthController extends AuthController {
  _SignedInAuthController([this.session = _session]);

  final Session session;

  @override
  AuthState build() => Authenticated(session);
}

class _EmptyOverviewApi implements TraineeOverviewApi {
  _EmptyOverviewApi([this.items = const [], this.trainings = const []]);

  final List<TraineeOverview> items;
  final List<TraineeTraining> trainings;
  final windows = <ScheduleWindow>[];

  @override
  Future<PersonalTrainingsSnapshot> fetchOwnCalendar(
    ScheduleWindow window,
  ) async {
    windows.add(window);
    return PersonalTrainingsSnapshot(
      checkedOn: DateTime(2026, 11, 4),
      checkedAt: DateTime(2026, 11, 4, 12),
      items: trainings,
    );
  }

  @override
  Future<TraineeOverviewList> fetchList() async => TraineeOverviewList(
    checkedOn: DateTime(2026, 11, 4),
    checkedAt: DateTime(2026, 11, 4, 12),
    items: items,
  );

  @override
  Future<TraineeOverviewDetails> fetchDetails(String customerId) =>
      throw UnimplementedError();

  @override
  Future<List<TraineeTraining>> fetchCalendar(
    String customerId,
    ScheduleWindow window,
  ) async => [];
}

class _FakeTraineesApi implements TraineesApi {
  _FakeTraineesApi({
    List<Trainee> trainees = const [],
    this.customers = const [],
  }) : trainees = [...trainees];

  final List<Trainee> trainees;
  final List<CustomerSummary> customers;
  final queries = <String>[];
  bool fails = false;
  int? assignStatus;
  int? createStatus;
  final createdAccounts =
      <({String email, String firstName, String lastName})>[];

  @override
  Future<List<Trainee>> fetchOwnTrainees() async {
    if (fails) {
      throw const ApiException(statusCode: 500, message: 'Server error');
    }
    return List.of(trainees);
  }

  @override
  Future<List<CustomerSummary>> searchCustomers(String query) async {
    queries.add(query);
    return [
      for (final customer in customers)
        if (customer.displayName.toLowerCase().contains(query.toLowerCase()))
          customer,
    ];
  }

  @override
  Future<Trainee> assign(String customerId) async {
    final status = assignStatus;
    if (status != null) {
      throw ApiException(statusCode: status, message: 'Error');
    }
    final customer = customers.firstWhere((c) => c.id == customerId);
    final trainee = _trainee(customer.id, customer.displayName);
    trainees.add(trainee);
    return trainee;
  }

  @override
  Future<void> unassign(String customerId) async {
    trainees.removeWhere((t) => t.customerId == customerId);
  }

  @override
  Future<NewClientAccount> createClientAccount({
    required String email,
    required String firstName,
    required String lastName,
  }) async {
    final status = createStatus;
    if (status != null) {
      throw ApiException(statusCode: status, message: 'Error');
    }
    createdAccounts.add((
      email: email.trim(),
      firstName: firstName.trim(),
      lastName: lastName.trim(),
    ));
    final name = '${firstName.trim()} ${lastName.trim()}';
    trainees.add(_trainee('c-new', name, isAwaitingActivation: true));
    return NewClientAccount(
      customerId: 'c-new',
      email: email.trim(),
      displayName: name,
      expiresAt: DateTime(2026, 11, 10),
    );
  }
}

Trainee _trainee(
  String id,
  String name, {
  bool isChild = false,
  DateTime? birthDate,
  bool isAwaitingActivation = false,
}) => Trainee(
  customerId: id,
  displayName: name,
  isChild: isChild,
  birthDate: birthDate,
  isActive: true,
  assignedAt: DateTime(2026, 10, 1),
  isAwaitingActivation: isAwaitingActivation,
);

TraineePass _pass({int left = 3, int? total = 8, bool low = true}) =>
    TraineePass(
      id: 'pass',
      productName: 'Pakiet PT',
      status: 'ACTIVE',
      entriesRemaining: left,
      entriesTotal: total,
      validFrom: DateTime(2026, 10, 1),
      validUntil: DateTime(2026, 12, 7),
      serviceTypeIds: const ['pt'],
      eligible: true,
      lowBalance: low,
    );

TraineeOverview _overview(
  String id,
  String name, {
  TraineePass? pass,
  DateTime? next,
}) => TraineeOverview(
  customerId: id,
  displayName: name,
  isActive: true,
  availability: pass == null ? 'NO_AVAILABLE_PASS' : 'AVAILABLE',
  primaryPassId: pass?.id,
  passes: [?pass],
  nextTraining: next == null
      ? null
      : TraineeTraining(
          event: ScheduleEvent(
            id: 'next-$id',
            kind: EventKind.personalTraining,
            status: EventStatus.scheduled,
            title: 'Trening personalny',
            serviceTypeName: 'Trening personalny',
            startsAt: next,
            endsAt: next.add(const Duration(hours: 1)),
            capacity: 1,
            staff: const [],
            roomNames: const ['Sala PT'],
          ),
          reservationId: 'r-$id',
          trainerConfirmedAt: null,
          clientConfirmedAt: null,
          attendance: 'UNMARKED',
          settlementStatus: 'PENDING',
          funding: 'PASS_RESERVED',
          passId: pass?.id,
          passName: pass?.productName,
          requiresAttention: false,
          customerName: name,
        ),
  attentionTraining: null,
);

void main() {
  Future<void> pumpScreen(
    WidgetTester tester,
    TraineesApi api, {
    Session session = _session,
    List<TraineeOverview> overviews = const [],
    List<TraineeTraining> trainings = const [],
  }) async {
    tester.view.physicalSize = const Size(600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/trainer/trainees',
      routes: [
        GoRoute(
          path: '/trainer/trainees',
          builder: (_, _) => const TraineesScreen(),
          routes: [
            GoRoute(
              path: 'new-cooperation',
              builder: (_, _) => const NewCooperationScreen(),
            ),
            GoRoute(
              path: 'new-client',
              builder: (_, _) => const NewClientAccountScreen(),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _SignedInAuthController(session),
          ),
          traineesApiProvider.overrideWithValue(api),
          traineeOverviewApiProvider.overrideWithValue(
            _EmptyOverviewApi(overviews, trainings),
          ),
          substitutionOffersProvider.overrideWith((ref, query) async => []),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildClientTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('pl'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// "+" and then the row leading to [location].
  Future<void> add(WidgetTester tester, String location) async {
    await tester.tap(find.byKey(const Key('addTrainee')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('addTrainee-$location')));
    await tester.pumpAndSettle();
  }

  Future<void> openSearch(WidgetTester tester) =>
      add(tester, '/trainer/trainees/new-cooperation');

  Future<void> openNewAccount(WidgetTester tester) =>
      add(tester, '/trainer/trainees/new-client');

  TraineeTraining problem(String id, String customerId) => TraineeTraining(
    event: ScheduleEvent(
      id: 'e-$id',
      kind: EventKind.personalTraining,
      status: EventStatus.scheduled,
      title: 'Trening personalny',
      serviceTypeName: 'Trening personalny',
      startsAt: DateTime(2026, 10, 20, 18),
      endsAt: DateTime(2026, 10, 20, 19),
      capacity: 1,
      staff: const [],
      roomNames: const ['Sala PT'],
    ),
    reservationId: 'r-$id',
    trainerConfirmedAt: null,
    clientConfirmedAt: null,
    attendance: 'UNMARKED',
    settlementStatus: 'OPEN',
    funding: 'PASS_RESERVED',
    passId: 'pass',
    passName: 'Pakiet PT',
    requiresAttention: true,
    customerId: customerId,
  );

  testWidgets(
    "lists the trainer's trainees with their pass and what needs the trainer",
    (tester) async {
      await pumpScreen(
        tester,
        _FakeTraineesApi(
          trainees: [
            _trainee(
              'c-1',
              'Zosia Dąbrowska',
              isChild: true,
              birthDate: DateTime(2015, 5, 12),
            ),
            _trainee('c-2', 'Katarzyna Zielińska'),
            _trainee('c-3', 'Adam Mazur'),
          ],
        ),
        overviews: [
          _overview(
            'c-1',
            'Zosia Dąbrowska',
            pass: _pass(),
            next: DateTime(2026, 11, 25, 19),
          ),
          _overview('c-2', 'Katarzyna Zielińska', pass: _pass(total: null)),
          _overview('c-3', 'Adam Mazur'),
        ],
        trainings: [
          problem('a', 'c-1'),
          problem('b', 'c-1'),
          problem('c', 'c-2'),
          for (var i = 0; i < 5; i++) problem('m$i', 'c-3'),
        ],
      );

      expect(find.text('Podopieczni'), findsOneWidget);
      expect(find.byTooltip('Dodaj podopiecznego'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('3 podopiecznych'), findsOneWidget);
      expect(find.text('ZD'), findsOneWidget);
      // One muted line with the pass.
      expect(find.text('Pakiet PT: 3 z 8 wejść'), findsOneWidget);
      expect(find.text('Pakiet PT: zostały 3 wejścia'), findsOneWidget);
      expect(find.text('Brak aktywnego pakietu'), findsOneWidget);
      final muted = tester.widget<Text>(find.text('Brak aktywnego pakietu'));
      // At most one orange line, only for what needs the trainer.
      expect(find.text('2 treningi do wyjaśnienia'), findsOneWidget);
      expect(find.text('1 trening do wyjaśnienia'), findsOneWidget);
      expect(find.text('5 treningów do wyjaśnienia'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('1 trening do wyjaśnienia')).style!.color,
        isNot(muted.style!.color),
      );
      // No birth date, "Dziecko", next training or menu.
      expect(find.textContaining('Dziecko'), findsNothing);
      expect(find.textContaining('12.05.2015'), findsNothing);
      expect(find.textContaining('25.11'), findsNothing);
      expect(find.textContaining(' · '), findsNothing);
      expect(find.byTooltip('Więcej'), findsNothing);
      expect(find.byIcon(Icons.more_horiz), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNWidgets(3));
    },
  );

  test('the pass line and the count of trainings to clear up', () {
    final l10n = lookupAppLocalizations(const Locale('pl'));
    expect(
      traineeListPassLine(l10n, _pass(left: 1, total: 1)),
      'Pakiet PT: 1 z 1 wejścia',
    );
    expect(
      traineeListPassLine(l10n, _pass(left: 1, total: null)),
      'Pakiet PT: zostało 1 wejście',
    );
    expect(
      traineeListPassLine(l10n, _pass(left: 0, total: null)),
      'Pakiet PT: zostało 0 wejść',
    );
    expect(
      traineeListPassLine(l10n, _pass(left: 22, total: null)),
      'Pakiet PT: zostały 22 wejścia',
    );
    expect(traineeListPassLine(l10n, null), 'Brak aktywnego pakietu');
    expect(l10n.traineesToClear(3), '3 treningi do wyjaśnienia');
    expect(l10n.traineesToClear(12), '12 treningów do wyjaśnienia');
    expect(l10n.traineesToClear(22), '22 treningi do wyjaśnienia');
    // The server names one outside the window that was read.
    expect(traineeAttentionCount(const [], problem('x', 'c')), 1);
    expect(traineeAttentionCount(const [], null), 0);
    expect(traineeAttentionWindow(DateTime(2026, 11, 4)), (
      from: DateTime(2026, 8, 4),
      to: DateTime(2026, 11, 5),
    ));
  });

  testWidgets('counts trainees in Polish and filters them by name', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      _FakeTraineesApi(
        trainees: [
          _trainee('c-1', 'Zosia Dąbrowska'),
          _trainee('c-2', 'Katarzyna Zielińska'),
        ],
      ),
    );
    expect(find.text('2 podopiecznych'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('traineesSearch')), 'ziel');
    await tester.pumpAndSettle();
    expect(find.text('1 podopieczny'), findsOneWidget);
    expect(find.text('Zosia Dąbrowska'), findsNothing);
    expect(find.text('Katarzyna Zielińska'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('traineesSearch')), 'xyz');
    await tester.pumpAndSettle();
    expect(find.text('Nie znaleziono podopiecznych.'), findsOneWidget);
  });

  testWidgets('the Podopieczni tab shows the list without inner tabs', (
    tester,
  ) async {
    await pumpScreen(tester, _FakeTraineesApi());
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Grupy'), findsNothing);
    expect(find.text('Zastępstwa'), findsNothing);
    expect(find.byTooltip('Powiadomienia'), findsOneWidget);
  });

  testWidgets('shows an empty state and a retry after a failure', (
    tester,
  ) async {
    final api = _FakeTraineesApi()..fails = true;
    await pumpScreen(tester, api);

    expect(
      find.text('Nie udało się pobrać listy podopiecznych.'),
      findsOneWidget,
    );

    api.fails = false;
    await tester.tap(find.text('Spróbuj ponownie'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Nie masz jeszcze podopiecznych'),
      findsOneWidget,
    );
  });

  testWidgets('"+" offers finding a client or creating an account', (
    tester,
  ) async {
    await pumpScreen(tester, _FakeTraineesApi());
    await tester.tap(find.byKey(const Key('addTrainee')));
    await tester.pumpAndSettle();

    expect(find.byType(AppSheet), findsOneWidget);
    expect(find.text('Dodaj podopiecznego'), findsWidgets);
    expect(find.text('Znajdź klienta studia'), findsOneWidget);
    expect(
      find.text('Osoba ma już konto. Rozpoczniesz z nią współpracę'),
      findsOneWidget,
    );
    expect(find.text('Załóż konto klientowi'), findsOneWidget);
    expect(
      find.text(
        'Wyślemy zaproszenie e-mailem i od razu dodamy do podopiecznych',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Znajdź klienta studia'));
    await tester.pumpAndSettle();
    expect(find.byType(NewCooperationScreen), findsOneWidget);
    expect(find.text('Nowa współpraca'), findsOneWidget);
  });

  testWidgets('registers a new cooperation with a found customer', (
    tester,
  ) async {
    final api = _FakeTraineesApi(
      trainees: [_trainee('c-1', 'Zosia Dąbrowska')],
      customers: [
        CustomerSummary(
          id: 'c-1',
          displayName: 'Zosia Dąbrowska',
          isChild: false,
          birthDate: null,
        ),
        CustomerSummary(
          id: 'c-2',
          displayName: 'Katarzyna Zielińska',
          isChild: false,
          birthDate: DateTime(1990, 5, 1),
        ),
      ],
    );
    await pumpScreen(tester, api);

    await openSearch(tester);
    expect(find.text('2 wyniki'), findsOneWidget);

    // The current trainee is shown, but cannot be chosen again.
    expect(find.textContaining('Już współpracujecie'), findsOneWidget);
    await tester.tap(find.text('Zosia Dąbrowska'));
    await tester.pump();
    final start = find.byKey(const Key('newCooperationStart'));
    expect(tester.widget<AppButton>(start).onPressed, isNull);

    await tester.enterText(
      find.byKey(const Key('newCooperationSearch')),
      'ziel',
    );
    await tester.pump(NewCooperationScreen.searchDelay);
    await tester.pumpAndSettle();
    expect(api.queries.last, 'ziel');
    expect(find.text('1 wynik'), findsOneWidget);
    expect(find.text('Zosia Dąbrowska'), findsNothing);
    expect(find.text('ur. 01.05.1990'), findsOneWidget);

    await tester.tap(find.text('Katarzyna Zielińska'));
    await tester.pump();
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    expect(tester.widget<AppButton>(start).onPressed, isNotNull);
    await tester.tap(start);
    await tester.pumpAndSettle();

    expect(
      find.text('Zarejestrowano współpracę z: Katarzyna Zielińska.'),
      findsOneWidget,
    );
    // Back on the list, which now includes the new trainee.
    expect(find.byType(NewCooperationScreen), findsNothing);
    expect(find.text('Katarzyna Zielińska'), findsOneWidget);
  });

  testWidgets('a child is described by age and guardian, not by gender', (
    tester,
  ) async {
    final api = _FakeTraineesApi(
      customers: [
        CustomerSummary(
          id: 'c-3',
          displayName: 'Ola Nowak',
          isChild: true,
          birthDate: DateTime(2017, 3, 4),
          guardians: const [(name: 'Anna Nowak', relation: 'PARENT')],
        ),
        CustomerSummary(
          id: 'c-4',
          displayName: 'Jan Kowalski',
          isChild: true,
          birthDate: DateTime(2016, 1, 2),
          guardians: const [(name: 'Ewa Kowalska', relation: 'LEGAL_GUARDIAN')],
        ),
        const CustomerSummary(
          id: 'c-5',
          displayName: 'Piotr Lis',
          isChild: true,
          birthDate: null,
        ),
      ],
    );
    await pumpScreen(tester, api);
    await openSearch(tester);

    expect(
      find.text('Dziecko · ur. 2017 · rodzic: Anna Nowak'),
      findsOneWidget,
    );
    expect(
      find.text('Dziecko · ur. 2016 · opiekun: Ewa Kowalska'),
      findsOneWidget,
    );
    expect(find.text('Dziecko'), findsOneWidget);
  });

  test('the search reads the guardians of a child when it sends them', () {
    final customer = CustomerSummary.fromJson({
      'id': 'c-3',
      'displayName': 'Ola Nowak',
      'kind': 'CHILD',
      'birthDate': '2017-03-04',
      'guardians': [
        {'displayName': 'Anna Nowak', 'relation': 'PARENT'},
      ],
    });
    expect(customer.guardians, [(name: 'Anna Nowak', relation: 'PARENT')]);
    expect(
      CustomerSummary.fromJson({
        'id': 'c-1',
        'displayName': 'Adam',
        'kind': 'ADULT',
        'birthDate': null,
      }).guardians,
      isEmpty,
    );
  });

  testWidgets('explains why the cooperation was not registered', (
    tester,
  ) async {
    final api = _FakeTraineesApi(
      customers: [
        CustomerSummary(
          id: 'c-2',
          displayName: 'Adam Mazur',
          isChild: false,
          birthDate: null,
        ),
      ],
    )..assignStatus = 422;
    await pumpScreen(tester, api);

    await openSearch(tester);
    await tester.tap(find.text('Adam Mazur'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('newCooperationStart')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Nie można rozpocząć współpracy'),
      findsOneWidget,
    );
    expect(find.byType(NewCooperationScreen), findsOneWidget);
  });

  testWidgets('creates a client account for a new trainee', (tester) async {
    final api = _FakeTraineesApi();
    await pumpScreen(tester, api);

    await openNewAccount(tester);
    expect(find.byType(NewClientAccountScreen), findsOneWidget);
    expect(find.text('Nowe konto klienta'), findsOneWidget);
    expect(
      find.text('Na ten adres wyślemy zaproszenie. Będzie to login klienta.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('e-mail z linkiem do ustawienia hasła'),
      findsOneWidget,
    );
    expect(
      find.text('Ma już konto? Znajdź na liście klientów'),
      findsOneWidget,
    );

    // Nothing is sent until the form is valid.
    await tester.tap(find.byKey(const Key('newClientSubmit')));
    await tester.pumpAndSettle();
    expect(find.text('To pole jest wymagane.'), findsNWidgets(3));
    await tester.enterText(find.byKey(const Key('newClientEmail')), 'julia@');
    await tester.pumpAndSettle();
    expect(find.text('Podaj poprawny adres e-mail.'), findsOneWidget);
    expect(api.createdAccounts, isEmpty);

    await tester.enterText(
      find.byKey(const Key('newClientFirstName')),
      ' Julia ',
    );
    await tester.enterText(
      find.byKey(const Key('newClientLastName')),
      'Kamińska',
    );
    await tester.enterText(
      find.byKey(const Key('newClientEmail')),
      'julia@example.com ',
    );
    await tester.tap(find.byKey(const Key('newClientSubmit')));
    await tester.pumpAndSettle();

    expect(api.createdAccounts.single, (
      email: 'julia@example.com',
      firstName: 'Julia',
      lastName: 'Kamińska',
    ));
    expect(
      find.text(
        'Założono konto: Julia Kamińska. Zaproszenie wysłano na julia@example.com.',
      ),
      findsOneWidget,
    );
    // Back on the list: the new trainee waits for the account activation.
    expect(find.byType(NewClientAccountScreen), findsNothing);
    expect(find.text('Julia Kamińska'), findsOneWidget);
    expect(find.textContaining('Czeka na aktywację konta'), findsOneWidget);
  });

  testWidgets('points to the search when the e-mail already has an account', (
    tester,
  ) async {
    final api = _FakeTraineesApi()..createStatus = 409;
    await pumpScreen(tester, api);

    await openNewAccount(tester);
    await tester.enterText(
      find.byKey(const Key('newClientFirstName')),
      'Julia',
    );
    await tester.enterText(
      find.byKey(const Key('newClientLastName')),
      'Kamińska',
    );
    await tester.enterText(
      find.byKey(const Key('newClientEmail')),
      'julia@example.com',
    );
    await tester.tap(find.byKey(const Key('newClientSubmit')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Konto z tym adresem e-mail już istnieje'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const Key('newClientFindExisting')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('newClientFindExisting')));
    await tester.pumpAndSettle();
    expect(find.byType(NewCooperationScreen), findsOneWidget);
    expect(find.byType(NewClientAccountScreen), findsNothing);
  });

  testWidgets('explains that the invitation e-mail was not sent', (
    tester,
  ) async {
    final api = _FakeTraineesApi()..createStatus = 502;
    await pumpScreen(tester, api);

    await openNewAccount(tester);
    await tester.enterText(
      find.byKey(const Key('newClientFirstName')),
      'Julia',
    );
    await tester.enterText(
      find.byKey(const Key('newClientLastName')),
      'Kamińska',
    );
    await tester.enterText(
      find.byKey(const Key('newClientEmail')),
      'julia@example.com',
    );
    await tester.tap(find.byKey(const Key('newClientSubmit')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Nie udało się wysłać zaproszenia'),
      findsOneWidget,
    );
    expect(find.byType(NewClientAccountScreen), findsOneWidget);
  });

  testWidgets('hides account creation without the permission', (tester) async {
    const withoutPermission = Session(
      accountId: 'trainer-account',
      displayName: 'Marek Nowak',
      roles: [AppRole.trainer],
      activeRole: AppRole.trainer,
      staffProfileId: 'staff-1',
      profiles: [],
      activeProfileId: null,
    );
    await pumpScreen(tester, _FakeTraineesApi(), session: withoutPermission);

    await tester.tap(find.byKey(const Key('addTrainee')));
    await tester.pumpAndSettle();
    expect(find.text('Znajdź klienta studia'), findsOneWidget);
    expect(find.text('Załóż konto klientowi'), findsNothing);

    await tester.tap(find.text('Znajdź klienta studia'));
    await tester.pumpAndSettle();
    expect(find.text('Nie znaleziono klientów.'), findsOneWidget);
    expect(find.byKey(const Key('newCooperationCreateAccount')), findsNothing);
  });

  testWidgets('the search leads to the new account form', (tester) async {
    await pumpScreen(tester, _FakeTraineesApi());

    await openSearch(tester);
    expect(find.text('Nie znaleziono klientów.'), findsOneWidget);
    expect(
      find.text('Nie ma tej osoby w studiu? Załóż konto klientowi'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('newCooperationCreateAccount')));
    await tester.pumpAndSettle();
    expect(find.byType(NewClientAccountScreen), findsOneWidget);
    expect(find.byType(NewCooperationScreen), findsNothing);
  });
}
