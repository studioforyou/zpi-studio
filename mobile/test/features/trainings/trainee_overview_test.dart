import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/core/platform/phone_dialer.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/passes/presentation/pass_entries.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/trainings/data/trainee_card_api.dart';
import 'package:mobile/features/trainings/data/trainee_makeups_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainee_profile_api.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/presentation/trainee_overview_screen.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

final _checkedOn = DateTime(2026, 11, 4);
final _checkedAt = DateTime(2026, 11, 4, 12);

Session _session({
  String account = 'account',
  String staff = 'staff',
  AppRole role = AppRole.trainer,
}) => Session(
  accountId: account,
  displayName: 'Marek Nowak',
  roles: const [AppRole.trainer, AppRole.client],
  activeRole: role,
  staffProfileId: staff,
  profiles: const [],
  activeProfileId: null,
);

class _Auth extends AuthController {
  @override
  AuthState build() => Authenticated(_session());
  void replace(Session session, {bool choosingRole = false}) =>
      state = Authenticated(session, choosingRole: choosingRole);
}

TraineePass _pass({
  String id = 'pass',
  String name = 'Pakiet PT',
  int? entries = 3,
  int? total,
  String status = 'ACTIVE',
  bool eligible = true,
}) => TraineePass(
  entriesTotal: total,
  id: id,
  productName: name,
  status: status,
  entriesRemaining: entries,
  validFrom: DateTime(2026, 10, 20),
  validUntil: DateTime(2026, 11, 30),
  serviceTypeIds: const ['pt'],
  eligible: eligible,
  lowBalance: eligible && entries != null && entries > 0 && entries <= 3,
);

TraineeTraining _training({
  String id = 'event',
  String funding = 'PASS_CONSUMED',
  String settlement = 'FINAL',
  bool future = false,
  bool trainer = true,
  bool participant = true,
  bool attention = false,
  bool cancelled = false,
  String attendance = 'PRESENT',
  String passId = 'pass',
  DateTime? at,
}) => TraineeTraining(
  event: ScheduleEvent(
    id: id,
    kind: EventKind.personalTraining,
    status: cancelled ? EventStatus.cancelled : EventStatus.scheduled,
    title: 'Trening personalny',
    serviceTypeName: 'Trening personalny',
    startsAt:
        at ?? (future ? DateTime(2026, 11, 5, 18) : DateTime(2026, 11, 4, 9)),
    endsAt:
        (at ?? (future ? DateTime(2026, 11, 5, 18) : DateTime(2026, 11, 4, 9)))
            .add(const Duration(hours: 1)),
    capacity: 1,
    staff: const [],
    roomNames: const ['Sala PT'],
  ),
  reservationId: 'reservation-$id',
  trainerConfirmedAt: trainer ? DateTime(2026, 11, 4, 10) : null,
  clientConfirmedAt: participant ? DateTime(2026, 11, 4, 10) : null,
  attendance: attendance,
  settlementStatus: settlement,
  funding: funding,
  passId: funding == 'NO_PASS' ? null : passId,
  passName: funding == 'NO_PASS' ? null : 'Pakiet PT',
  requiresAttention: attention,
);

TraineeOverview _overview({
  List<TraineePass>? passes,
  bool active = true,
  String availability = 'AVAILABLE',
  TraineeTraining? next,
  TraineeTraining? attention,
  String name = 'Tomasz Lewandowski',
}) => TraineeOverview(
  customerId: 'customer',
  displayName: name,
  isActive: active,
  availability: availability,
  primaryPassId: (passes ?? [_pass()]).firstOrNull?.id,
  passes: passes ?? [_pass()],
  nextTraining: next,
  attentionTraining: attention,
);

class _Api implements TraineeOverviewApi {
  _Api(this.overview);
  TraineeOverview overview;
  bool fails = false;
  int lists = 0;
  int details = 0;
  final calendarCalls = <ScheduleWindow>[];
  List<TraineeTraining> trainings = [];
  Future<TraineeOverviewDetails> Function()? detailLoad;

  @override
  Future<PersonalTrainingsSnapshot> fetchOwnCalendar(
    ScheduleWindow window,
  ) async => PersonalTrainingsSnapshot(
    checkedOn: _checkedOn,
    checkedAt: _checkedAt,
    items: trainings,
  );

  @override
  Future<TraineeOverviewList> fetchList() async {
    lists++;
    if (fails) {
      throw const ApiException(statusCode: 503, message: 'Unavailable');
    }
    return TraineeOverviewList(
      checkedOn: _checkedOn,
      checkedAt: _checkedAt,
      items: [overview],
    );
  }

  @override
  Future<TraineeOverviewDetails> fetchDetails(String customerId) async {
    details++;
    if (fails) {
      throw const ApiException(statusCode: 503, message: 'Unavailable');
    }
    return detailLoad?.call() ??
        TraineeOverviewDetails(
          checkedOn: _checkedOn,
          checkedAt: _checkedAt,
          trainee: overview,
        );
  }

  @override
  Future<List<TraineeTraining>> fetchCalendar(
    String customerId,
    ScheduleWindow window,
  ) async {
    calendarCalls.add(window);
    return trainings
        .where(
          (event) =>
              event.startsAt.isBefore(window.to) &&
              event.endsAt.isAfter(window.from),
        )
        .toList();
  }
}

class _Trainees implements TraineesApi {
  _Trainees({this.active = true});
  final bool active;
  @override
  Future<List<Trainee>> fetchOwnTrainees() async => [
    Trainee(
      customerId: 'customer',
      displayName: 'Tomasz Lewandowski',
      isChild: false,
      birthDate: null,
      isActive: active,
      assignedAt: DateTime(2026, 10, 1),
    ),
  ];
  @override
  Future<Trainee> assign(String customerId) => throw UnimplementedError();
  @override
  Future<List<CustomerSummary>> searchCustomers(String query) async => [];
  final unassigned = <String>[];
  @override
  Future<void> unassign(String customerId) async => unassigned.add(customerId);
  @override
  Future<NewClientAccount> createClientAccount({
    required String email,
    required String firstName,
    required String lastName,
  }) => throw UnimplementedError();
}

class _ProfileApi implements TraineeProfileApi {
  _ProfileApi({this.child = false, this.guardians = const []});
  final bool child;
  final List<TraineeGuardian> guardians;

  @override
  Future<TraineeProfile> fetch(String customerId) async => TraineeProfile(
    customerId: customerId,
    displayName: 'Tomasz Lewandowski',
    isChild: child,
    birthDate: DateTime(1990, 4, 12),
    phone: '+48 600 100 200',
    emergencyContactName: 'Anna Lewandowska',
    emergencyPhone: '+48 600 300 400',
    guardians: guardians,
    assignedAt: DateTime(2026, 10, 1),
  );
}

class _Substitutions implements SubstitutionApi {
  List<SubstitutionRequest> own = [];

  @override
  Future<List<SubstitutionRequest>> fetchOwn(ScheduleWindow window) async =>
      own;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CardApi implements TraineeCardApi {
  _CardApi({this.health = HealthAccess.notShared});
  final HealthAccess health;
  int fetches = 0;

  @override
  Future<TraineeCard> fetch(String customerId) async {
    fetches++;
    return TraineeCard(
      customerId: customerId,
      goals: 'Pierwsze podciągnięcie na drążku.',
      sportExperience: null,
      version: 1,
      updatedAt: DateTime(2026, 10, 30),
      updatedBy: 'Marek Nowak',
      healthAccess: health,
      healthNotes: const [],
    );
  }

  @override
  Future<TraineeCard> update(
    String customerId, {
    required String goals,
    required String sportExperience,
    required int version,
  }) => throw UnimplementedError();

  @override
  Future<HealthNote> addHealthNote(
    String customerId, {
    required HealthNoteKind kind,
    required String description,
  }) => throw UnimplementedError();

  @override
  Future<HealthNote> archiveHealthNote(String customerId, String noteId) =>
      throw UnimplementedError();
}

class _Services implements ScheduleServiceTypesApi {
  @override
  Future<Map<String, ScheduleServiceType>> fetchAll() async => const {
    'pt': ScheduleServiceType(
      id: 'pt',
      level: null,
      minAge: null,
      maxAge: null,
      name: 'Personal 1:1',
    ),
  };
}

class _Dialer implements PhoneDialer {
  final dialled = <String>[];
  @override
  bool get canDial => true;
  @override
  Future<void> dial(String number) async => dialled.add(number);
}

class _NoMakeups implements TraineeMakeupsApi {
  @override
  Future<TraineeMakeups> fetch(String customerId) async => TraineeMakeups(
    checkedOn: _checkedOn,
    totalCount: 0,
    nearestExpiresAt: null,
    items: const [],
    limits: const [],
  );
}

class _Adapter implements HttpClientAdapter {
  Map<String, dynamic> body = {};
  int status = 200;
  final calls = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  _Api api, {
  bool list = false,
  bool active = true,
  bool settle = true,
  double width = 600,
  double height = 1300,
  double scale = 1,
  _CardApi? cards,
  _ProfileApi? profile,
  _Substitutions? substitutions,
  _Trainees? trainees,
  _Dialer? dialer,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      authControllerProvider.overrideWith(_Auth.new),
      traineeOverviewApiProvider.overrideWithValue(api),
      traineeProfileApiProvider.overrideWithValue(profile ?? _ProfileApi()),
      substitutionApiProvider.overrideWithValue(
        substitutions ?? _Substitutions(),
      ),
      traineeCardApiProvider.overrideWithValue(cards ?? _CardApi()),
      traineeMakeupsApiProvider.overrideWithValue(_NoMakeups()),
      traineesApiProvider.overrideWithValue(
        trainees ?? _Trainees(active: active),
      ),
      scheduleServiceTypesApiProvider.overrideWithValue(_Services()),
      phoneDialerProvider.overrideWithValue(dialer ?? _Dialer()),
    ],
  );
  final router = GoRouter(
    initialLocation: list ? '/trainer/trainees' : '/trainer/trainees/customer',
    routes: [
      GoRoute(
        path: '/trainer/schedule',
        builder: (_, state) => Scaffold(body: Text('grafik:${state.uri}')),
      ),
      GoRoute(
        path: '/trainer/trainees',
        builder: (_, _) => const Scaffold(body: TraineesTab()),
        routes: [
          GoRoute(
            path: ':customerId',
            builder: (_, state) => TraineeOverviewScreen(
              customerId: state.pathParameters['customerId']!,
            ),
            routes: [
              GoRoute(
                path: 'plan',
                builder: (_, state) => Scaffold(
                  body: Text(
                    'plan:${(state.extra! as CustomerSummary).displayName}',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    container.dispose();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildClientTheme(Brightness.light),
        locale: const Locale('pl'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return container;
}

void main() {
  test(
    'reads package and session contracts with UTC calendar bounds using GET only',
    () async {
      final adapter = _Adapter();
      final api = TraineeOverviewApi(Dio()..httpClientAdapter = adapter);
      adapter.body = {
        'checkedOn': '2026-11-04',
        'checkedAt': '2026-11-04T12:00:00Z',
        'items': [
          {
            'customerId': 'customer',
            'displayName': 'Tomasz',
            'isActive': true,
            'availability': 'AVAILABLE',
            'primaryPassId': 'pass',
            'passes': [
              {
                'id': 'pass',
                'productName': 'PT',
                'status': 'ACTIVE',
                'entriesRemaining': null,
                'validFrom': '2026-10-01',
                'validUntil': '2026-11-30',
                'serviceTypeIds': ['pt'],
                'eligible': true,
                'lowBalance': false,
              },
            ],
            'nextTraining': null,
            'attentionTraining': null,
          },
        ],
      };
      final result = await api.fetchList();
      expect(result.checkedOn, DateTime(2026, 11, 4));
      expect(result.checkedAt.isUtc, isTrue);
      expect(result.items.single.primaryPass!.entriesRemaining, isNull);
      expect(
        result.items.single.passes.single.validUntil,
        DateTime(2026, 11, 30),
      );
      adapter.body = {'items': []};
      final window = (from: DateTime(2026, 11, 2), to: DateTime(2026, 11, 9));
      await api.fetchCalendar('customer', window);
      expect(
        adapter.calls.last.path,
        '/api/v1/me/trainees/customer/personal-trainings',
      );
      expect(
        adapter.calls.last.queryParameters['from'],
        window.from.toUtc().toIso8601String(),
      );
      expect(adapter.calls.every((request) => request.method == 'GET'), isTrue);
      adapter.status = 403;
      adapter.body = {'code': 'ACCESS_DENIED', 'message': 'Denied'};
      await expectLater(
        api.fetchDetails('customer'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.statusCode,
            'status',
            403,
          ),
        ),
      );
    },
  );

  testWidgets('opens a trainee from the list with their name and four tabs', (
    tester,
  ) async {
    final api = _Api(_overview());
    await _pump(tester, api, list: true);
    await tester.tap(find.text('Tomasz Lewandowski'));
    await tester.pumpAndSettle();

    expect(find.byType(TraineeOverviewScreen), findsOneWidget);
    expect(api.details, 1);
    // The name in one line, cut when too long; an adult has no subtitle.
    final name = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('traineeHeader')),
        matching: find.text('Tomasz Lewandowski'),
      ),
    );
    expect(name.maxLines, 1);
    expect(name.overflow, TextOverflow.ellipsis);
    expect(find.text('Trening personalny'), findsNothing);
    expect(find.textContaining('zgoda'), findsNothing);
    final tabs = find.byType(AppTabs);
    for (final label in ['Pakiety', 'Historia', 'Karta', 'Profil']) {
      expect(
        find.descendant(of: tabs, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(find.byType(TabBar), findsNothing);
  });

  group('the subtitle under the name', () {
    TraineeProfile profile({
      bool child = false,
      List<TraineeGuardian> guardians = const [],
    }) => TraineeProfile(
      customerId: 'c',
      displayName: 'Ola Nowak',
      isChild: child,
      birthDate: null,
      phone: null,
      emergencyContactName: null,
      emergencyPhone: null,
      guardians: guardians,
      assignedAt: DateTime(2026, 10, 1),
    );
    final l10n = lookupAppLocalizations(const Locale('pl'));

    test('an adult has none', () {
      expect(traineeSubtitle(l10n, profile()), isNull);
    });

    test('a child names the parent or the guardian, never a gender', () {
      expect(
        traineeSubtitle(
          l10n,
          profile(
            child: true,
            guardians: const [
              TraineeGuardian(
                displayName: 'Anna Nowak',
                phone: null,
                relation: 'PARENT',
              ),
            ],
          ),
        ),
        'Dziecko, rodzic: Anna Nowak',
      );
      expect(
        traineeSubtitle(
          l10n,
          profile(
            child: true,
            guardians: const [
              TraineeGuardian(
                displayName: 'Ewa Kowalska',
                phone: null,
                relation: 'LEGAL_GUARDIAN',
              ),
            ],
          ),
        ),
        'Dziecko, opiekun: Ewa Kowalska',
      );
      expect(traineeSubtitle(l10n, profile(child: true)), 'Dziecko');
    });
  });

  testWidgets('a child shows the parent under the name, without the consent', (
    tester,
  ) async {
    await _pump(
      tester,
      _Api(_overview()),
      profile: _ProfileApi(
        child: true,
        guardians: const [
          TraineeGuardian(
            displayName: 'Anna Lewandowska',
            phone: null,
            relation: 'PARENT',
          ),
        ],
      ),
      cards: _CardApi(health: HealthAccess.granted),
    );
    expect(find.text('Dziecko, rodzic: Anna Lewandowska'), findsOneWidget);
    expect(find.textContaining('zgoda'), findsNothing);
  });

  Finder richText(String text) => find.byWidgetPredicate(
    (widget) => widget is RichText && widget.text.toPlainText() == text,
  );

  testWidgets(
    'Pakiety shows the pass like the client: entries, bar, validity',
    (tester) async {
      final api =
          _Api(
              _overview(
                passes: [_pass(total: 8)],
                next: _training(future: true, funding: 'PASS_RESERVED'),
              ),
            )
            ..trainings = [
              _training(id: 'a', future: true, funding: 'PASS_RESERVED'),
              _training(
                id: 'b',
                funding: 'PASS_RESERVED',
                at: DateTime(2026, 11, 12, 18),
              ),
              // Cancelled, of another pass or past: not reserved.
              _training(
                id: 'c',
                cancelled: true,
                funding: 'PASS_RESERVED',
                at: DateTime(2026, 11, 13, 18),
              ),
              _training(
                id: 'd',
                funding: 'PASS_RESERVED',
                passId: 'other',
                at: DateTime(2026, 11, 14, 18),
              ),
              _training(id: 'e', at: DateTime(2026, 11, 2, 9)),
            ];
      await _pump(tester, api);

      expect(find.text('Pakiet PT'), findsOneWidget);
      expect(find.text('Aktywny'), findsOneWidget);
      expect(find.text('Personal 1:1'), findsOneWidget);
      expect(richText('Pozostało 3 z 8 wejść'), findsOneWidget);
      final bar = tester.widget<PassEntryBar>(find.byType(PassEntryBar));
      expect((bar.used, bar.reserved, bar.free), (3, 2, 3));
      expect(find.text('wykorzystane'), findsOneWidget);
      expect(find.text('zarezerwowane'), findsOneWidget);
      expect(find.text('wolne'), findsOneWidget);
      expect(find.text('ważny do 30.11.2026 (26 dni)'), findsOneWidget);
      // Nothing orange about the pass.
      expect(find.text('Kończy się pakiet'), findsNothing);
      expect(find.text('Pakiet niedługo się kończy'), findsNothing);
      expect(find.byKey(const Key('traineeAttention')), findsNothing);
      expect(find.text('Napisz'), findsOneWidget);
      expect(find.text('Zaplanuj trening'), findsOneWidget);
    },
  );

  for (final (entries, text) in [
    (1, 'Pozostało 1 wejście'),
    (2, 'Pozostało 2 wejścia'),
    (4, 'Pozostało 4 wejścia'),
    (5, 'Pozostało 5 wejść'),
    (12, 'Pozostało 12 wejść'),
    (22, 'Pozostało 22 wejścia'),
  ]) {
    testWidgets('without the total: "$text"', (tester) async {
      await _pump(tester, _Api(_overview(passes: [_pass(entries: entries)])));
      expect(richText(text), findsOneWidget);
    });
  }

  testWidgets('a pass ending soon is not framed in orange', (tester) async {
    final api = _Api(
      _overview(
        passes: [
          TraineePass(
            id: 'pass',
            productName: 'Pakiet PT',
            status: 'ACTIVE',
            entriesRemaining: 0,
            entriesTotal: 8,
            validFrom: DateTime(2026, 10, 1),
            validUntil: DateTime(2026, 11, 8),
            serviceTypeIds: const ['pt'],
            eligible: false,
            lowBalance: false,
          ),
        ],
      ),
    );
    await _pump(tester, api);
    expect(richText('Pozostało 0 z 8 wejść'), findsOneWidget);
    expect(find.text('ważny do 8.11.2026 (4 dni)'), findsOneWidget);
    expect(find.text('Pakiet niedługo się kończy'), findsNothing);
    expect(find.text('Brak wejść'), findsNothing);
  });

  testWidgets(
    'without the total only the number left; other active passes in a picker',
    (tester) async {
      final api = _Api(
        _overview(
          passes: [
            _pass(),
            _pass(id: 'open', name: 'PT Open', entries: null),
            _pass(
              id: 'suspended',
              name: 'PT zawieszony',
              status: 'SUSPENDED',
              eligible: false,
            ),
          ],
        ),
      );
      await _pump(tester, api);
      expect(richText('Pozostało 3 z 8 wejść'), findsNothing);
      // Like the client's line, without "z m" and without the bar.
      final left = richText('Pozostało 3 wejścia');
      expect(left, findsOneWidget);
      final block = find.byKey(const Key('traineePassBlock'));
      expect(
        tester.getTopLeft(left).dx,
        tester.getTopLeft(find.byKey(const Key('traineePassPicker'))).dx,
      );
      expect(
        tester.getTopLeft(left).dx,
        greaterThan(tester.getTopLeft(block).dx),
      );
      expect(find.byType(PassEntryBar), findsNothing);
      expect(find.byType(PassEntryLegend), findsNothing);
      expect(find.text('PT zawieszony'), findsNothing);
      expect(find.text('Brak zaplanowanego treningu'), findsOneWidget);

      await tester.tap(find.byKey(const Key('traineePassPicker')));
      await tester.pumpAndSettle();
      expect(find.text('PT zawieszony'), findsNothing);
      await tester.tap(find.text('PT Open').last);
      await tester.pumpAndSettle();
      expect(find.text('Bez limitu wejść'), findsOneWidget);
    },
  );

  testWidgets('without an active pass says who assigns one; expired fold', (
    tester,
  ) async {
    TraineePass expired(String id, DateTime until) => TraineePass(
      id: id,
      productName: 'Pakiet PT $id',
      status: 'EXPIRED',
      entriesRemaining: 0,
      entriesTotal: 8,
      validFrom: DateTime(2026, 8, 1),
      validUntil: until,
      serviceTypeIds: const ['pt'],
      eligible: false,
      lowBalance: false,
    );
    final api = _Api(
      _overview(
        passes: [
          expired('A', DateTime(2026, 9, 30)),
          expired('B', DateTime(2026, 10, 31)),
        ],
      ),
    );
    await _pump(tester, api);
    expect(find.text('Brak aktywnego pakietu'), findsOneWidget);
    expect(
      find.text(
        'Tomasz nie ma pakietu na treningi personalne. Pakiet przypisuje '
        'studio. Ostatni skończył się 31.10.2026.',
      ),
      findsOneWidget,
    );
    expect(find.text('Pakiet PT A'), findsNothing);
    await tester.tap(find.text('Wygasłe (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Pakiet PT A'), findsOneWidget);
    expect(find.text('Pakiet PT B'), findsOneWidget);
    expect(find.text('1.08.2026–31.10.2026'), findsOneWidget);
  });

  testWidgets('trainings to clear up lead to Historia on their month', (
    tester,
  ) async {
    final api =
        _Api(
            _overview(
              attention: _training(
                id: 'late',
                attention: true,
                settlement: 'OPEN',
                trainer: false,
                at: DateTime(2026, 10, 20, 17),
              ),
            ),
          )
          ..trainings = [
            _training(
              id: 'late',
              attention: true,
              settlement: 'OPEN',
              trainer: false,
              at: DateTime(2026, 10, 20, 17),
            ),
            _training(
              id: 'early',
              attention: true,
              settlement: 'DISPUTED',
              at: DateTime(2026, 10, 2, 17),
            ),
          ];
    await _pump(tester, api);

    final strip = find.byKey(const Key('traineeAttention'));
    expect(
      find.descendant(
        of: strip,
        matching: find.text('2 treningi do wyjaśnienia'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.descendant(of: strip, matching: find.text('Zobacz')));
    await tester.pumpAndSettle();

    expect(find.text('Październik 2026'), findsOneWidget);
    expect(api.calendarCalls.last.from, DateTime(2026, 10));
    expect(
      find.byKey(const Key('traineeTraining-reservation-late')),
      findsOneWidget,
    );

    // The training's sheet says what is missing.
    await tester.tap(find.byKey(const Key('traineeTraining-reservation-late')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Brakuje potwierdzenia odbycia treningu przez trenera.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the next training opens in the Grafik on its day', (
    tester,
  ) async {
    await _pump(
      tester,
      _Api(_overview(next: _training(future: true, funding: 'PASS_RESERVED'))),
    );
    final next = find.byKey(const Key('traineeNextTraining'));
    expect(
      find.descendant(of: next, matching: find.text('NAJBLIŻSZY TRENING')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: next, matching: find.text('Czwartek 5.11, 18:00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: next, matching: find.text('Sala PT')),
      findsOneWidget,
    );
    // Flush with the page padding on the right, centred on the date block.
    final button = tester.getRect(
      find.byKey(const Key('traineeShowInCalendar')),
    );
    final when = tester.getRect(find.text('Czwartek 5.11, 18:00'));
    final room = tester.getRect(find.text('Sala PT'));
    final screen = tester.getSize(find.byType(MaterialApp));
    expect(screen.width - button.right, when.left);
    expect(button.center.dy, closeTo((when.top + room.bottom) / 2, 0.5));
    await tester.tap(find.text('Zobacz w kalendarzu'));
    await tester.pumpAndSettle();
    expect(
      find.text('grafik:/trainer/schedule?day=2026-11-05&event=event'),
      findsOneWidget,
    );
  });

  testWidgets('"Zaplanuj trening" opens the form for this trainee', (
    tester,
  ) async {
    await _pump(tester, _Api(_overview()));
    final write = tester.getRect(find.byKey(const Key('traineeWrite')));
    final plan = tester.getRect(find.byKey(const Key('traineePlan')));
    final screen = tester.getSize(find.byType(MaterialApp));
    expect(write.width, lessThan(plan.width));
    // The bar fills the row with the same padding on both sides.
    expect(write.left, greaterThan(0));
    expect(screen.width - plan.right, write.left);
    expect(plan.left - write.right, greaterThan(0));
    expect(plan.left - write.right, lessThan(write.left));
    await tester.tap(find.byKey(const Key('traineePlan')));
    await tester.pumpAndSettle();
    expect(find.text('plan:Tomasz Lewandowski'), findsOneWidget);
  });

  testWidgets(
    'Historia lists the month with its summary and only needed lines',
    (tester) async {
      final subs = _Substitutions()
        ..own = [
          SubstitutionRequest(
            id: 'r',
            eventId: 'ahead',
            status: 'OPEN',
            reason: null,
            createdAt: DateTime(2026, 11, 3),
            canCancel: true,
          ),
          SubstitutionRequest(
            id: 'r2',
            eventId: 'claimed',
            status: 'CLAIMED',
            reason: null,
            createdAt: DateTime(2026, 11, 3),
            canCancel: false,
            substituteTrainer: 'Ewa Nowak',
          ),
        ];
      final api = _Api(_overview())
        ..trainings = [
          _training(id: 'done', at: DateTime(2026, 11, 2, 17)),
          _training(
            id: 'disputed',
            settlement: 'DISPUTED',
            participant: false,
            at: DateTime(2026, 11, 3, 17),
          ),
          _training(
            id: 'unconfirmed',
            trainer: false,
            settlement: 'OPEN',
            at: DateTime(2026, 11, 1, 17),
          ),
          _training(
            id: 'client',
            participant: false,
            settlement: 'OPEN',
            at: DateTime(2026, 11, 1, 12),
          ),
          _training(
            id: 'cancelled',
            cancelled: true,
            at: DateTime(2026, 11, 1, 8),
          ),
          _training(
            id: 'ahead',
            future: true,
            funding: 'PASS_RESERVED',
            settlement: 'OPEN',
            trainer: false,
            participant: false,
            at: DateTime(2026, 11, 20, 17),
          ),
          _training(
            id: 'claimed',
            future: true,
            funding: 'PASS_RESERVED',
            settlement: 'OPEN',
            trainer: false,
            participant: false,
            at: DateTime(2026, 11, 27, 16),
          ),
        ];
      await _pump(tester, api, substitutions: subs);
      await tester.tap(find.text('Historia'));
      await tester.pumpAndSettle();

      expect(find.text('Listopad 2026'), findsOneWidget);
      final summary = find.byKey(const Key('traineeTrainingsSummary'));
      String cell(String label) => tester
          .widget<Text>(
            find
                .descendant(
                  of: find.ancestor(
                    of: find.descendant(
                      of: summary,
                      matching: find.text(label),
                    ),
                    matching: find.byType(Column),
                  ),
                  matching: find.byType(Text),
                )
                .first,
          )
          .data!;
      expect(cell('rozliczone'), '1');
      expect(cell('do wyjaśnienia'), '3');
      expect(cell('zaplanowane'), '2');
      expect(cell('odwołane'), '1');

      Finder inRow(String id, Finder finder) => find.descendant(
        of: find.byKey(Key('traineeTraining-reservation-$id')),
        matching: finder,
      );
      // "27.11" with "Pt, 16:00" under it.
      expect(inRow('claimed', find.text('27.11')), findsOneWidget);
      expect(inRow('claimed', find.text('Pt, 16:00')), findsOneWidget);
      expect(inRow('claimed', find.text('Trening personalny')), findsOneWidget);

      final orange = tester
          .widget<Text>(find.text('Szukasz zastępstwa'))
          .style!
          .color;
      expect(
        tester
            .widget<Text>(
              find.text('Przejmie Ewa Nowak, czeka na decyzję studia'),
            )
            .style!
            .color,
        orange,
      );
      final muted = tester
          .widget<Text>(find.text('Zgłoszona niezgodność, rozstrzyga studio'))
          .style!
          .color;
      expect(muted, isNot(orange));
      expect(
        inRow('unconfirmed', find.text('Brakuje Twojego potwierdzenia')),
        findsOneWidget,
      );
      expect(
        inRow('client', find.text('Brakuje potwierdzenia podopiecznego')),
        findsOneWidget,
      );
      // A settled and a cancelled training have no line.
      expect(inRow('done', find.textContaining('Brak')), findsNothing);
      expect(inRow('cancelled', find.textContaining('Brak')), findsNothing);
      expect(inRow('done', find.text('Rozliczony')), findsOneWidget);
      expect(inRow('cancelled', find.text('Odwołany')), findsOneWidget);
      expect(inRow('disputed', find.text('Spór')), findsOneWidget);
      expect(inRow('client', find.text('Do sprawdzenia')), findsOneWidget);
      expect(inRow('ahead', find.text('Zaplanowany')), findsOneWidget);
      expect(find.textContaining('Potwierdzili'), findsNothing);
      expect(find.textContaining(' · '), findsNothing);
    },
  );

  testWidgets('Historia moves between months and keeps it on resume', (
    tester,
  ) async {
    final api = _Api(_overview());
    await _pump(tester, api);
    await tester.tap(find.text('Historia'));
    await tester.pumpAndSettle();
    expect(
      find.text('W tym miesiącu nie ma treningów z tym podopiecznym.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Poprzedni miesiąc'));
    await tester.pumpAndSettle();
    expect(find.text('Październik 2026'), findsOneWidget);
    expect(api.calendarCalls.last.from, DateTime(2026, 10));
    final calls = api.calendarCalls.length;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(api.details, greaterThan(1));
    expect(api.calendarCalls.length, greaterThan(calls));
    expect(api.calendarCalls.last.from, DateTime(2026, 10));
    expect(find.text('Październik 2026'), findsOneWidget);
  });

  testWidgets(
    'empty packages and no qualifications are distinct from a failed load',
    (tester) async {
      final api = _Api(
        _overview(passes: [], availability: 'NO_QUALIFIED_SERVICES'),
      )..fails = true;
      await _pump(tester, api);
      expect(
        find.text('Nie udało się pobrać pakietów i treningów.'),
        findsOneWidget,
      );
      expect(find.text('Brak aktywnego pakietu'), findsNothing);
      api.fails = false;
      await tester.tap(find.text('Spróbuj ponownie'));
      await tester.pumpAndSettle();
      expect(find.text('Brak aktywnego pakietu'), findsOneWidget);
      expect(
        find.text('Brak kwalifikacji do treningów personalnych'),
        findsOneWidget,
      );
      expect(api.details, 2);
    },
  );

  testWidgets(
    'hides a late result after account changes and removes trainer data in another role',
    (tester) async {
      final late = Completer<TraineeOverviewDetails>();
      final api = _Api(_overview())..detailLoad = () => late.future;
      final container = await _pump(tester, api, settle: false);
      await tester.pump();
      final auth = container.read(authControllerProvider.notifier) as _Auth;
      api.detailLoad = null;
      api.overview = _overview(name: 'Nowy podopieczny');
      auth.replace(_session(account: 'another', staff: 'another-staff'));
      await tester.pumpAndSettle();
      late.complete(
        TraineeOverviewDetails(
          checkedOn: _checkedOn,
          checkedAt: _checkedAt,
          trainee: _overview(name: 'Dawny podopieczny'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nowy podopieczny'), findsOneWidget);
      expect(find.text('Dawny podopieczny'), findsNothing);
      auth.replace(
        _session(
          account: 'another',
          staff: 'another-staff',
          role: AppRole.client,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nowy podopieczny'), findsNothing);
      expect(find.text('Pakiet PT'), findsNothing);
    },
  );

  testWidgets(
    'keeps the trainee row usable on a narrow screen with larger text',
    (tester) async {
      final api = _Api(
        _overview(
          next: _training(future: true, funding: 'PASS_RESERVED'),
          attention: _training(attention: true),
        ),
      );
      await _pump(tester, api, list: true, width: 320, height: 900, scale: 1.6);
      expect(
        find.text('Pakiet PT: zostały 3 wejścia').hitTestable(),
        findsOneWidget,
      );
      expect(
        find.text('1 trening do wyjaśnienia').hitTestable(),
        findsOneWidget,
      );
      expect(find.textContaining('18:00'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Tomasz Lewandowski'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Zobacz w kalendarzu'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Zobacz w kalendarzu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zobacz w kalendarzu'));
      await tester.pumpAndSettle();
      expect(find.textContaining('grafik:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('prevents opening inactive trainees', (tester) async {
    final api = _Api(
      _overview(
        passes: [_pass(entries: 4)],
        active: false,
        availability: 'INACTIVE',
      ),
    );
    await _pump(tester, api, list: true, active: false);
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    expect(find.text('Profil nieaktywny'), findsOneWidget);
    await tester.tap(find.text('Tomasz Lewandowski'));
    await tester.pumpAndSettle();
    expect(find.byType(TraineeOverviewScreen), findsNothing);
    expect(api.details, 0);
  });

  testWidgets('Profil shows the details with "Zadzwoń" next to the phones', (
    tester,
  ) async {
    final dialer = _Dialer();
    await _pump(tester, _Api(_overview(passes: [_pass()])), dialer: dialer);
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('traineeHistoryEntry')), findsOneWidget);
    expect(find.text('Historia zmian'), findsOneWidget);
    expect(find.text('DANE'), findsOneWidget);
    expect(find.text('Typ'), findsNothing);
    expect(find.textContaining('12.04.1990 ('), findsOneWidget);
    expect(find.textContaining(' lat)'), findsOneWidget);
    expect(find.text('+48 600 100 200'), findsOneWidget);
    expect(find.text('1.10.2026'), findsOneWidget);
    expect(find.text('KONTAKT AWARYJNY'), findsOneWidget);
    expect(find.text('Osoba'), findsOneWidget);
    expect(find.text('Anna Lewandowska'), findsOneWidget);
    expect(find.text('+48 600 300 400'), findsOneWidget);
    expect(find.text('OPIEKUNOWIE'), findsNothing);
    expect(find.text('Zadzwoń'), findsNWidgets(2));
    // The number can still be selected and copied.
    expect(
      find.ancestor(
        of: find.text('+48 600 100 200'),
        matching: find.byType(SelectableText),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('call-+48 600 100 200')));
    await tester.pumpAndSettle();
    expect(dialer.dialled, ['+48 600 100 200']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a child has the guardians with their phones', (tester) async {
    await _pump(
      tester,
      _Api(_overview()),
      profile: _ProfileApi(
        child: true,
        guardians: const [
          TraineeGuardian(
            displayName: 'Joanna Lewandowska',
            phone: '+48 600 111 222',
            relation: 'PARENT',
          ),
          TraineeGuardian(
            displayName: 'Ewa Kowalska',
            phone: null,
            relation: 'LEGAL_GUARDIAN',
          ),
        ],
      ),
    );
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('OPIEKUNOWIE'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Rodzic'), findsOneWidget);
    expect(find.text('Joanna Lewandowska'), findsOneWidget);
    expect(find.text('Opiekun'), findsOneWidget);
    expect(find.text('Ewa Kowalska'), findsOneWidget);
    expect(find.byKey(const Key('call-+48 600 111 222')), findsOneWidget);
  });

  testWidgets('ends the cooperation from the bottom of Profil', (tester) async {
    final trainees = _Trainees();
    await _pump(tester, _Api(_overview()), list: true, trainees: trainees);
    // No menu on the list rows any more.
    expect(find.byIcon(Icons.more_horiz), findsNothing);
    await tester.tap(find.text('Tomasz Lewandowski'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('traineeEndCooperation')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('traineeEndCooperation')));
    await tester.pumpAndSettle();
    expect(find.text('Zakończyć współpracę?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirmEndCooperation')));
    await tester.pumpAndSettle();
    expect(trainees.unassigned, ['customer']);
    expect(find.byType(TraineeOverviewScreen), findsNothing);
    expect(
      find.text('Zakończono współpracę z: Tomasz Lewandowski.'),
      findsOneWidget,
    );
  });

  testWidgets('shows the trainee card in its own tab and refreshes it', (
    tester,
  ) async {
    final cards = _CardApi();
    await _pump(tester, _Api(_overview(passes: [_pass()])), cards: cards);
    await tester.tap(find.text('Karta'));
    await tester.pumpAndSettle();
    expect(find.text('CELE'), findsOneWidget);
    expect(find.text('DOŚWIADCZENIE SPORTOWE'), findsOneWidget);
    expect(find.text('Edytuj'), findsNWidgets(2));
    expect(find.text('Pierwsze podciągnięcie na drążku.'), findsOneWidget);
    expect(find.text('Nie uzupełniono'), findsOneWidget);
    expect(find.text('Marek Nowak, 30.10.2026'), findsOneWidget);
    expect(find.text('ZDROWIE'), findsOneWidget);
    expect(
      find.text('Dane zdrowotne podopiecznego nie zostały Ci udostępnione.'),
      findsOneWidget,
    );
    expect(
      find.text('Kartę widzą i uzupełniają wszyscy trenerzy podopiecznego.'),
      findsOneWidget,
    );
    final loaded = cards.fetches;

    // The shared card may change on another trainer's device.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(cards.fetches, greaterThan(loaded));
    expect(tester.takeException(), isNull);
  });

  test('parses the profile contract and computes full years of age', () {
    final profile = TraineeProfile.fromJson({
      'customerId': 'child',
      'displayName': 'Zosia Dąbrowska',
      'kind': 'CHILD',
      'birthDate': '2015-05-12',
      'phone': null,
      'emergencyContactName': null,
      'emergencyPhone': null,
      'guardians': [
        {
          'displayName': 'Joanna Dąbrowska',
          'phone': '+48 600 111 222',
          'relation': 'PARENT',
        },
      ],
      'assignedAt': '2026-10-01T10:00:00Z',
    });
    expect(profile.isChild, isTrue);
    expect(profile.phone, isNull);
    expect(profile.guardians.single.phone, '+48 600 111 222');
    expect(profile.ageOn(DateTime(2026, 5, 11)), 10);
    expect(profile.ageOn(DateTime(2026, 5, 12)), 11);
  });
}
