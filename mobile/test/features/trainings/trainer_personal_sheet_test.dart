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
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/passes/presentation/pass_entries.dart';
import 'package:mobile/features/schedule/data/class_planning_api.dart';
import 'package:mobile/features/schedule/data/reschedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/schedule/presentation/reschedule_event_screen.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/trainer_personal_sheet.dart';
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
);

class _Auth extends AuthController {
  @override
  AuthState build() => const Authenticated(_session);
}

final _now = DateTime.now();
final _upcoming = DateTime(_now.year, _now.month, _now.day + 2, 10);
final _past = DateTime(_now.year, _now.month, _now.day - 2, 10);

TraineeTraining _training({
  DateTime? startsAt,
  bool lead = true,
  EventStatus status = EventStatus.scheduled,
  String? passId = 'pass-1',
  String settlement = 'OPEN',
  String funding = 'PASS_RESERVED',
  bool attention = false,
  DateTime? trainerConfirmedAt,
}) {
  final start = startsAt ?? _upcoming;
  return TraineeTraining(
    event: ScheduleEvent(
      id: 'event-1',
      kind: EventKind.personalTraining,
      status: status,
      title: 'Trening personalny',
      serviceTypeName: 'Trening personalny',
      startsAt: start,
      endsAt: start.add(const Duration(hours: 1)),
      capacity: 1,
      staff: [
        EventStaff(
          staffId: 'staff-1',
          displayName: 'Marek Nowak',
          isLead: lead,
        ),
      ],
      roomNames: const ['Siłownia'],
      roomIds: const ['gym'],
      eventVersion: 2,
    ),
    reservationId: 'reservation-1',
    trainerConfirmedAt: trainerConfirmedAt,
    clientConfirmedAt: null,
    attendance: 'UNMARKED',
    settlementStatus: settlement,
    funding: funding,
    passId: passId,
    passName: passId == null ? null : 'Pakiet 10 treningów',
    requiresAttention: attention,
    customerId: 'customer-1',
    customerName: 'Monika Dąbrowska',
  );
}

TraineePass _pass({int? total = 10}) => TraineePass(
  id: 'pass-1',
  productName: 'Pakiet 10 treningów',
  status: 'ACTIVE',
  entriesRemaining: 3,
  validFrom: null,
  validUntil: null,
  serviceTypeIds: const [],
  eligible: true,
  lowBalance: true,
  entriesTotal: total,
);

class _ScheduleApi implements ScheduleApi {
  _ScheduleApi(this.event);

  final ScheduleEvent event;

  @override
  Future<ScheduleEvent> fetchOwnEvent(String eventId) async => event;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RescheduleApi implements RescheduleApi {
  @override
  Future<PlanPreview> preview(String eventId, ReschedulePlan plan) =>
      throw UnimplementedError();

  @override
  Future<ScheduleEvent> reschedule(String eventId, ReschedulePlan plan) =>
      throw UnimplementedError();
}

class _Conversations extends ConversationsApi {
  _Conversations() : super(Dio());

  final started = <String>[];
  int? failure;

  @override
  Future<Conversation> startWithTrainee(String customerId) async {
    if (failure case final status?) {
      throw ApiException(statusCode: status, message: 'Error');
    }
    started.add(customerId);
    return Conversation(
      id: 'chat-$customerId',
      kind: ConversationKind.direct,
      title: 'Monika Dąbrowska',
      counterpart: const ChatPerson(
        accountId: 'client',
        displayName: 'Monika Dąbrowska',
      ),
      clientsCanReply: true,
      hasLeft: false,
      isClosed: false,
      isLeader: false,
      canWrite: true,
      canHide: false,
      leaders: const [],
      members: const [],
    );
  }
}

void main() {
  late _Conversations conversations;

  setUp(() => conversations = _Conversations());

  Future<void> pumpSheet(
    WidgetTester tester,
    TraineeTraining training, {
    List<TraineePass> passes = const [],
    SubstitutionState substitution = const SubstitutionState(canRequest: false),
  }) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  showTrainerPersonalSheet(context, training, DateTime.now()),
              child: const Text('open'),
            ),
          ),
        ),
        GoRoute(
          path: '/trainer/trainees/:id',
          builder: (_, state) => Text('trainee ${state.pathParameters['id']}'),
        ),
        GoRoute(
          path: '/trainer/messages/chat/:id',
          builder: (_, state) => Text('chat ${state.pathParameters['id']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          scheduleApiProvider.overrideWithValue(_ScheduleApi(training)),
          rescheduleApiProvider.overrideWithValue(_RescheduleApi()),
          planningRoomsProvider.overrideWith(
            (_) async => const [
              PlanningRoom(id: 'gym', name: 'Siłownia', maxPeople: 10),
            ],
          ),
          conversationsApiProvider.overrideWithValue(conversations),
          ownSubstitutionStateProvider.overrideWith(
            (ref, query) async => substitution,
          ),
          traineeOverviewProvider.overrideWith(
            (ref, query) async => TraineeOverviewDetails(
              checkedOn: _now,
              checkedAt: _now,
              trainee: TraineeOverview(
                customerId: query.customerId,
                displayName: 'Monika Dąbrowska',
                isActive: true,
                availability: 'AVAILABLE',
                primaryPassId: 'pass-1',
                passes: passes,
                nextTraining: null,
                attentionTraining: null,
              ),
            ),
          ),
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
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  StatusDot status(WidgetTester tester) =>
      tester.widget<StatusDot>(find.byKey(const Key('trainerPersonalStatus')));

  Future<void> tapRow(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('a pass with its total shows the entries left and the bar', (
    tester,
  ) async {
    await pumpSheet(tester, _training(), passes: [_pass()]);

    expect(find.text('Trening personalny'), findsOneWidget);
    expect(find.text('Monika Dąbrowska'), findsOneWidget);
    expect(find.text('Siłownia'), findsOneWidget);
    expect(status(tester).label, 'Zaplanowany');
    expect(find.text('Pakiet 10 treningów'), findsOneWidget);
    expect(find.text('zostały 3 wejścia'), findsOneWidget);
    expect(find.text('3 z 10'), findsOneWidget);
    final bar = tester.widget<PassEntryBar>(find.byType(PassEntryBar));
    expect((bar.used, bar.reserved, bar.free), (7, 0, 3));
    expect(find.byKey(const Key('trainerPersonalNoPass')), findsNothing);
  });

  testWidgets('without the total only the entries left show', (tester) async {
    await pumpSheet(tester, _training(), passes: [_pass(total: null)]);

    expect(find.text('Pakiet 10 treningów'), findsOneWidget);
    expect(find.text('zostały 3 wejścia'), findsOneWidget);
    expect(find.text('3 z 10'), findsNothing);
    expect(find.byType(PassEntryBar), findsNothing);
  });

  testWidgets('without a pass a strip says so', (tester) async {
    await pumpSheet(
      tester,
      _training(passId: null, funding: 'NO_PASS'),
      passes: [_pass()],
    );

    expect(find.byKey(const Key('trainerPersonalNoPass')), findsOneWidget);
    expect(find.text('Brak pakietu'), findsOneWidget);
    expect(find.byKey(const Key('trainerPersonalPass')), findsNothing);
    expect(find.text('Poza pakietem'), findsOneWidget);
  });

  testWidgets('a dispute shows as the status with what needs attention', (
    tester,
  ) async {
    await pumpSheet(
      tester,
      _training(
        startsAt: _past,
        status: EventStatus.completed,
        settlement: 'DISPUTED',
        funding: 'PASS_CONSUMED',
        attention: true,
        trainerConfirmedAt: _past,
      ),
      passes: [_pass()],
    );

    expect(status(tester).label, 'Klient zgłosił niezgodność');
    expect(status(tester).tone, StatusTone.warning);
    expect(find.textContaining('Do treningu zgłoszono spór'), findsOneWidget);
    expect(find.text('Trener: Potwierdzone\nUczestnik: Oczekuje'), findsOne);
    // A held training cannot be moved any more.
    expect(find.byKey(const Key('trainerPersonalReschedule')), findsNothing);
  });

  testWidgets('a held training is settled or not settled from the pass', (
    tester,
  ) async {
    await pumpSheet(
      tester,
      _training(
        startsAt: _past,
        status: EventStatus.completed,
        settlement: 'FINAL',
        funding: 'PASS_CONSUMED',
      ),
    );
    expect(status(tester).label, 'Rozliczony');
    expect(status(tester).tone, StatusTone.ok);

    await tester.pumpWidget(const SizedBox());
    await pumpSheet(
      tester,
      _training(startsAt: _past, status: EventStatus.completed),
    );
    expect(status(tester).label, 'Nie rozliczono z pakietu');
    expect(status(tester).tone, StatusTone.warning);
  });

  testWidgets('the lead moves an upcoming training, an assistant cannot', (
    tester,
  ) async {
    await pumpSheet(tester, _training());
    await tapRow(tester, 'trainerPersonalReschedule');
    expect(find.byType(RescheduleEventScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pumpSheet(tester, _training(lead: false));
    expect(find.byKey(const Key('trainerPersonalReschedule')), findsNothing);
  });

  testWidgets('writes to the trainee', (tester) async {
    await pumpSheet(tester, _training());
    await tapRow(tester, 'trainerPersonalWrite');

    expect(conversations.started, ['customer-1']);
    expect(find.text('chat chat-customer-1'), findsOneWidget);
  });

  testWidgets('a trainee without an account cannot be written to', (
    tester,
  ) async {
    conversations.failure = 422;
    await pumpSheet(tester, _training());
    await tapRow(tester, 'trainerPersonalWrite');

    expect(
      find.text('Ten klient nie ma konta, do którego można napisać.'),
      findsOneWidget,
    );
    expect(find.byType(TrainerPersonalSheet), findsOneWidget);
  });

  testWidgets('opens the trainee instead of the sheet', (tester) async {
    await pumpSheet(tester, _training());
    await tapRow(tester, 'trainerPersonalTrainee');

    expect(find.byType(TrainerPersonalSheet), findsNothing);
    expect(find.text('trainee customer-1'), findsOneWidget);
  });

  testWidgets('asks for a substitution, or shows the request asked for', (
    tester,
  ) async {
    await pumpSheet(
      tester,
      _training(),
      substitution: const SubstitutionState(canRequest: true),
    );
    await tapRow(tester, 'requestSubstitution');
    expect(find.byKey(const Key('sendSubstitution')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pumpSheet(
      tester,
      _training(),
      substitution: SubstitutionState(
        canRequest: false,
        request: SubstitutionRequest(
          id: 'request-1',
          eventId: 'event-1',
          status: 'OPEN',
          reason: null,
          createdAt: _now,
          canCancel: true,
        ),
      ),
    );
    expect(find.byKey(const Key('substitutionStrip')), findsOneWidget);
    expect(find.text('Szukasz zastępstwa'), findsOneWidget);
    expect(find.text('Wycofaj'), findsOneWidget);
    expect(find.byKey(const Key('requestSubstitution')), findsNothing);
  });

  testWidgets('explains the marks of a training', (tester) async {
    await pumpSheet(tester, _training());
    await tapRow(tester, 'trainerPersonalLegend');

    expect(find.byType(AppSheet).last, findsOneWidget);
    expect(find.text('Trener i uczestnik'), findsOneWidget);
  });
}
