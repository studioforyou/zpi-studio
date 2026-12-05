import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app/shell/client_shell.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';
import 'package:mobile/features/schedule/data/series_changes.dart';
import 'package:mobile/app/app.dart';
import 'package:mobile/app/config/app_config.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_repository.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/auth/choice_store.dart';
import 'package:mobile/core/auth/fake_auth_repository.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/core/push/devices_api.dart';
import 'package:mobile/core/push/push_device.dart';
import 'package:mobile/core/push/push_messaging.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/communication/data/notifications_api.dart';
import 'package:mobile/features/passes/data/makeup_credits_api.dart';
import 'package:mobile/features/passes/data/passes_api.dart';
import 'package:mobile/features/communication/data/open_conversation.dart';
import 'package:mobile/features/communication/presentation/messages_screen.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';
import 'package:mobile/features/schedule/data/studio_trainers.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/schedule/presentation/client/calendar_strip.dart';
import 'package:mobile/features/schedule/presentation/substitution_offer_sheet.dart';
import 'package:mobile/features/trainings/presentation/trainer_class_sheet.dart';
import 'package:mobile/features/trainings/data/event_participants_api.dart';
import 'package:mobile/features/trainings/data/group_classes_api.dart';
import 'package:mobile/features/trainings/data/personal_trainings_api.dart';
import '../trainings/group_class_fixtures.dart';

class _Push implements PushMessaging {
  _Push({this.allowed = true, this.currentToken = 'token-1'});

  bool allowed;
  String? currentToken;
  final refreshes = StreamController<String>.broadcast();
  final opened = StreamController<PushMessage>.broadcast();
  final foreground = StreamController<PushMessage>.broadcast();
  PushMessage? initial;

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<String?> token() async => currentToken;

  @override
  Stream<String> get onTokenRefresh => refreshes.stream;

  @override
  Stream<PushMessage> get onForegroundMessage => foreground.stream;

  @override
  Stream<PushMessage> get onOpened => opened.stream;

  @override
  Future<PushMessage?> initialMessage() async => initial;
}

class _Devices implements DevicesApi {
  final registered = <(String, String)>[];
  final unregistered = <String>[];

  @override
  Future<void> register(String token, {required String platform}) async =>
      registered.add((token, platform));

  @override
  Future<void> unregister(String token) async => unregistered.add(token);
}

class _Notifications implements NotificationsApi {
  _Notifications({this.items = const [], this.unread = 0});

  List<AppNotification> items;
  int unread;
  int unreadAboutMessages = 0;
  final fetched = <String>[];
  final read = <String>[];
  final readAll = <String>[];

  @override
  Future<NotificationPage> fetch(String role, {int page = 0}) async {
    fetched.add(role);
    return NotificationPage(
      items: items,
      page: page,
      totalItems: items.length,
      totalPages: items.isEmpty ? 0 : 1,
    );
  }

  @override
  Future<UnreadNotifications> unreadCount(String role) async =>
      UnreadNotifications(count: unread, newMessages: unreadAboutMessages);

  @override
  Future<void> markRead(String notificationId) async {
    read.add(notificationId);
    items = [
      for (final item in items)
        if (item.id == notificationId && item.isUnread)
          AppNotification(
            id: item.id,
            type: item.type,
            title: item.title,
            body: item.body,
            data: item.data,
            createdAt: item.createdAt,
            role: item.role,
            subjectProfileId: item.subjectProfileId,
            readAt: DateTime.now(),
          )
        else
          item,
    ];
    unread = items.where((item) => item.isUnread).length;
    unreadAboutMessages = items
        .where((item) => item.isUnread && item.type == 'NEW_MESSAGE')
        .length;
  }

  @override
  Future<void> markAllRead(String role) async {
    readAll.add(role);
    unread = 0;
  }
}

/// No conversation loads: the tests only follow where a message opens.
class _Conversations extends ConversationsApi {
  _Conversations() : super(Dio());

  @override
  Future<List<ConversationSummary>> fetchConversations() async => const [];

  @override
  Future<int> fetchUnreadCount() async => 0;

  @override
  Future<Conversation> fetchConversation(String id) async =>
      throw const ApiException(statusCode: 404, message: 'Not found');

  @override
  Future<MessagePage> fetchMessages(
    String conversationId, {
    String? before,
    String? after,
    String? deletedSince,
  }) async => const MessagePage(items: [], hasMore: false);

  @override
  Future<void> markRead(String conversationId) async {}
}

AppNotification _reminder({String id = 'n1', bool unread = true}) =>
    AppNotification(
      id: id,
      type: 'CLASS_REMINDER',
      role: 'CLIENT',
      subjectProfileId: 'child-2',
      title: 'Klient · Maria: Przypomnienie o zajęciach',
      body: 'Pole dance: jutro, godz. 18:00. Sala: Duża.',
      data: const {'eventId': 'event-1', 'profileId': 'child-2'},
      createdAt: DateTime.now(),
      readAt: unread ? null : DateTime.now(),
    );

/// The trainer's class `e2`, in three days; other events are no longer
/// theirs.
final _classDay = () {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + 3);
}();

ScheduleEvent _ownEvent(String id) {
  if (id != 'e2') {
    throw const ApiException(statusCode: 404, message: 'Not found');
  }
  final startsAt = _classDay.add(const Duration(hours: 18));
  return ScheduleEvent(
    id: id,
    kind: EventKind.groupClass,
    status: EventStatus.scheduled,
    title: 'Pole dance',
    serviceTypeName: null,
    startsAt: startsAt,
    endsAt: startsAt.add(const Duration(hours: 1)),
    capacity: 10,
    staff: const [
      EventStaff(staffId: 'staff-1', displayName: 'Anna', isLead: true),
    ],
    roomNames: const ['Sala 1'],
  );
}

class _Participants implements EventParticipantsApi {
  @override
  Future<EventAttendance> fetchAttendance(String eventId) async =>
      EventAttendance(
        eventStatus: EventStatus.scheduled,
        markingOpensAt: DateTime(2100),
        markingClosesAt: DateTime(2100, 1, 2),
        markingOpen: false,
        participants: const [],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The substitution [id] another trainer offers, in two days.
SubstitutionOffer _offer(String id) {
  final now = DateTime.now();
  final startsAt = DateTime(now.year, now.month, now.day + 2, 18);
  return SubstitutionOffer(
    id: id,
    eventId: 'e1',
    version: 1,
    status: 'REJECTED',
    kind: 'CLASS',
    title: 'Pole dance',
    rooms: 'Sala 1',
    startsAt: startsAt,
    endsAt: startsAt.add(const Duration(hours: 1)),
    originalTrainer: 'Ewa Wiśniewska',
    approvalRequired: true,
    canClaim: false,
    canWithdraw: false,
  );
}

void main() {
  group('push device', () {
    ProviderContainer container(_Push push, _Devices devices) {
      final container = ProviderContainer(
        overrides: [
          pushMessagingProvider.overrideWithValue(push),
          devicesApiProvider.overrideWithValue(devices),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('registers its token, follows refreshes and unregisters', () async {
      final push = _Push();
      final devices = _Devices();
      final device = container(push, devices).read(pushDeviceProvider);

      await device.register();
      expect(devices.registered, [('token-1', 'ANDROID')]);

      push.refreshes.add('token-2');
      await pumpEventQueue();
      expect(devices.registered.last, ('token-2', 'ANDROID'));

      await device.unregister();
      await device.unregister();
      expect(devices.unregistered, ['token-2']);

      // Signed out: a refreshed token no longer belongs to anyone.
      push.refreshes.add('token-3');
      await pumpEventQueue();
      expect(devices.registered, hasLength(2));
    });

    test('a refused permission or a missing token registers nothing', () async {
      final devices = _Devices();
      await container(
        _Push(allowed: false),
        devices,
      ).read(pushDeviceProvider).register();
      await container(
        _Push(currentToken: null),
        devices,
      ).read(pushDeviceProvider).register();
      expect(devices.registered, isEmpty);
    });
  });

  group('in the app', () {
    Future<ProviderContainer> pumpApp(
      WidgetTester tester, {
      required _Push push,
      required _Devices devices,
      required _Notifications notifications,
      AuthRepository? auth,
      List<ClassQuery>? classReads,
      bool granted = false,
      int unreadMessages = 0,
    }) async {
      final container = ProviderContainer(
        // An event no longer the trainer's fails once, without retries.
        retry: (_, _) => null,
        overrides: [
          authRepositoryProvider.overrideWithValue(
            auth ?? FakeAuthRepository(),
          ),
          choiceStoreProvider.overrideWithValue(InMemoryChoiceStore()),
          groupClassesProvider.overrideWith((ref, query) async => const []),
          classReservationsProvider.overrideWith(
            (ref, query) async => const [],
          ),
          groupClassProvider.overrideWith((ref, query) async {
            classReads?.add(query);
            return GroupClass.fromJson(
              granted
                  ? groupClassJson(
                      reserved: true,
                      profileId: query.scope.profileId,
                    )
                  : offeredClassJson(),
            );
          }),
          classParticipantsProvider.overrideWith(
            (ref, query) async => const [],
          ),
          scheduleServiceTypesProvider.overrideWith((ref) async => const {}),
          studioTrainersProvider.overrideWith((ref) async => const []),
          ownPassesProvider.overrideWith((ref, profileId) async => const []),
          passOfferProvider.overrideWith(
            (ref) async => const PassOffer(products: [], serviceNames: {}),
          ),
          makeupCreditsProvider.overrideWith(
            (ref, query) async => const MakeupCreditPage(
              items: [],
              page: 0,
              totalItems: 0,
              totalPages: 0,
            ),
          ),
          personalTrainingsProvider.overrideWith(
            (ref, query) async => const [],
          ),
          pushMessagingProvider.overrideWithValue(push),
          devicesApiProvider.overrideWithValue(devices),
          notificationsApiProvider.overrideWithValue(notifications),
          conversationsApiProvider.overrideWithValue(_Conversations()),
          unreadMessagesProvider.overrideWith(
            (ref, accountId) => Stream.value(unreadMessages),
          ),
          scheduleChangesProvider.overrideWith(
            (ref, owner) => Stream.value([]),
          ),
          // The trainer's Grafik.
          ownScheduleProvider.overrideWith((ref, query) async => const []),
          ownSubstitutionsProvider.overrideWith((ref, query) async => []),
          substitutionOffersProvider.overrideWith((ref, query) async => []),
          substitutionOfferProvider.overrideWith(
            (ref, query) async => _offer(query.id),
          ),
          ownScheduleEventProvider.overrideWith(
            (ref, query) async => _ownEvent(query.eventId),
          ),
          ownSubstitutionStateProvider.overrideWith(
            (ref, query) async => const SubstitutionState(canRequest: false),
          ),
          eventParticipantsApiProvider.overrideWithValue(_Participants()),
          conversationsProvider.overrideWith(
            (ref, accountId) async => const [],
          ),
          appConfigProvider.overrideWithValue(
            const AppConfig(
              flavor: AppFlavor.dev,
              apiBaseUrl: 'http://localhost',
            ),
          ),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppButton, 'Zaloguj się'));
      await tester.pumpAndSettle();
      return container;
    }

    String location(ProviderContainer container) =>
        container.read(appRouterProvider).state.matchedLocation;

    testWidgets('signing in registers the device, signing out removes it', (
      tester,
    ) async {
      final devices = _Devices();
      final container = await pumpApp(
        tester,
        push: _Push(),
        devices: devices,
        notifications: _Notifications(),
      );
      expect(devices.registered, [('token-1', 'ANDROID')]);

      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(devices.unregistered, ['token-1']);
    });

    testWidgets(
      'a tapped reminder about a child opens the child\'s reservations',
      (tester) async {
        final push = _Push();
        final notifications = _Notifications();
        final container = await pumpApp(
          tester,
          push: push,
          devices: _Devices(),
          notifications: notifications,
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();

        push.opened.add(
          const PushMessage(
            data: {
              'type': 'CLASS_REMINDER',
              'notificationId': 'n1',
              'profileId': 'child-2',
            },
          ),
        );
        await tester.pumpAndSettle();

        final session =
            (container.read(authControllerProvider) as Authenticated).session;
        expect(session.activeProfileId, 'child-2');
        expect(location(container), clientReservationsPath);
        expect(notifications.read, ['n1']);
      },
    );

    for (final type in ['WAITLIST_PLACE_OFFERED', 'WAITLIST_PLACE_GRANTED']) {
      testWidgets('$type opens the exact class in the child profile', (
        tester,
      ) async {
        final push = _Push();
        final reads = <ClassQuery>[];
        final notifications = _Notifications();
        final container = await pumpApp(
          tester,
          push: push,
          devices: _Devices(),
          notifications: notifications,
          classReads: reads,
          granted: type == 'WAITLIST_PLACE_GRANTED',
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();
        // Start in the trainer role to exercise both role and participant switching.
        container
            .read(authControllerProvider.notifier)
            .choose(const SessionChoice(role: AppRole.trainer));
        await tester.pumpAndSettle();
        push.opened.add(
          PushMessage(
            data: {
              'type': type,
              'notificationId': 'waitlist-note',
              'profileId': 'child-2',
              'eventId': 'class-1',
            },
          ),
        );
        await tester.pumpAndSettle();
        final session =
            (container.read(authControllerProvider) as Authenticated).session;
        expect(session.activeRole, AppRole.client);
        expect(session.activeProfileId, 'child-2');
        expect(location(container), clientClassDetailsLocation('class-1'));
        expect(reads.last.scope.profileId, 'child-2');
        expect(notifications.read, ['waitlist-note']);
        expect(
          find.text(
            type == 'WAITLIST_PLACE_OFFERED'
                ? 'Potwierdź miejsce'
                : 'Masz rezerwację',
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('CLASS_BOOKING_OPENED opens the class in the child profile', (
      tester,
    ) async {
      final push = _Push();
      final reads = <ClassQuery>[];
      final notifications = _Notifications();
      final container = await pumpApp(
        tester,
        push: push,
        devices: _Devices(),
        notifications: notifications,
        classReads: reads,
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();
      push.opened.add(
        const PushMessage(
          data: {
            'type': 'CLASS_BOOKING_OPENED',
            'notificationId': 'opened-note',
            'profileId': 'child-2',
            'eventId': 'class-1',
          },
        ),
      );
      await tester.pumpAndSettle();
      final session =
          (container.read(authControllerProvider) as Authenticated).session;
      expect(session.activeRole, AppRole.client);
      expect(session.activeProfileId, 'child-2');
      expect(location(container), clientClassDetailsLocation('class-1'));
      expect(reads.last.scope.profileId, 'child-2');
      expect(notifications.read, ['opened-note']);
    });

    testWidgets(
      'a waitlist notification tapped before login opens after choosing the account',
      (tester) async {
        final push = _Push()
          ..initial = const PushMessage(
            data: {
              'type': 'WAITLIST_PLACE_OFFERED',
              'profileId': 'child-2',
              'eventId': 'class-1',
            },
          );
        final reads = <ClassQuery>[];
        final container = await pumpApp(
          tester,
          push: push,
          devices: _Devices(),
          notifications: _Notifications(),
          classReads: reads,
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();
        expect(location(container), clientClassDetailsLocation('class-1'));
        expect(reads.last.scope.profileId, 'child-2');
      },
    );

    testWidgets(
      'an inaccessible participant never opens another persons class',
      (tester) async {
        final push = _Push();
        final reads = <ClassQuery>[];
        final container = await pumpApp(
          tester,
          push: push,
          devices: _Devices(),
          notifications: _Notifications(),
          classReads: reads,
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();
        push.opened.add(
          const PushMessage(
            data: {
              'type': 'WAITLIST_PLACE_OFFERED',
              'profileId': 'removed-child',
              'eventId': 'class-1',
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(location(container), clientNotificationsPath);
        expect(reads, isEmpty);
        expect(
          (container.read(authControllerProvider) as Authenticated)
              .session
              .activeProfileId,
          'self',
        );
      },
    );

    testWidgets(
      'tapping the in-app offer opens the same class and marks it read',
      (tester) async {
        final notifications = _Notifications(
          items: [
            AppNotification(
              id: 'offer',
              type: 'WAITLIST_PLACE_OFFERED',
              title: 'Maria: Zwolniło się miejsce',
              body: 'Pole dance. Potwierdź miejsce do 13.11, 15:30.',
              data: const {'profileId': 'child-2', 'eventId': 'class-1'},
              createdAt: DateTime.now(),
            ),
          ],
        );
        final reads = <ClassQuery>[];
        final container = await pumpApp(
          tester,
          push: _Push(),
          devices: _Devices(),
          notifications: notifications,
          classReads: reads,
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wiadomości'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Powiadomienia'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Maria: Zwolniło się miejsce'));
        await tester.pumpAndSettle();
        expect(location(container), clientClassDetailsLocation('class-1'));
        expect(reads.last.scope.profileId, 'child-2');
        expect(notifications.read, ['offer']);
      },
    );

    testWidgets(
      'a tapped pass notification about a child opens the renewal of the '
      'child\'s pass',
      (tester) async {
        final push = _Push();
        final notifications = _Notifications();
        final container = await pumpApp(
          tester,
          push: push,
          devices: _Devices(),
          notifications: notifications,
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();

        push.opened.add(
          const PushMessage(
            data: {
              'type': 'PASS_LAST_ENTRY_USED',
              'notificationId': 'n2',
              'passId': 'pass-1',
              'profileId': 'child-2',
            },
          ),
        );
        await tester.pumpAndSettle();

        final session =
            (container.read(authControllerProvider) as Authenticated).session;
        expect(session.activeProfileId, 'child-2');
        expect(location(container), clientPassRenewalLocation('pass-1'));
        expect(notifications.read, ['n2']);
      },
    );

    testWidgets('the inbox lists the active role\'s notifications', (
      tester,
    ) async {
      final notifications = _Notifications(items: [_reminder()], unread: 1);
      final container = await pumpApp(
        tester,
        push: _Push(),
        devices: _Devices(),
        notifications: notifications,
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Wiadomości'));
      await tester.pumpAndSettle();
      // The unread badge on the bell in the header.
      expect(
        find.descendant(of: find.byType(CountBadge), matching: find.text('1')),
        findsOneWidget,
      );
      // The messages screen does not list notifications; the bell opens them.
      expect(
        find.text('Klient · Maria: Przypomnienie o zajęciach'),
        findsNothing,
      );
      await tester.tap(find.byTooltip('Powiadomienia'));
      await tester.pumpAndSettle();
      expect(location(container), clientNotificationsPath);
      expect(notifications.fetched.last, 'CLIENT');
      expect(
        find.text('Klient · Maria: Przypomnienie o zajęciach'),
        findsOneWidget,
      );

      await tester.tap(find.text('Oznacz jako przeczytane'));
      await tester.pumpAndSettle();
      expect(notifications.readAll, ['CLIENT']);

      // Back on the messages screen the bell has no number any more.
      await tester.tap(find.text('Wstecz'));
      await tester.pumpAndSettle();
      expect(location(container), clientMessagesPath);
      expect(find.byType(CountBadge), findsNothing);
    });

    testWidgets('the trainer bell opens the trainer notifications and '
        'older trainer links still open', (tester) async {
      final notifications = _Notifications(unread: 1);
      final container = await pumpApp(
        tester,
        push: _Push(),
        devices: _Devices(),
        notifications: notifications,
      );
      await tester.ensureVisible(find.text('Trener'));
      await tester.tap(find.text('Trener'));
      await tester.pumpAndSettle();
      expect(location(container), trainerSchedulePath);

      // Every trainer tab has the bell in its header.
      await tester.tap(find.byTooltip('Powiadomienia'));
      await tester.pumpAndSettle();
      expect(location(container), trainerNotificationsPath);
      expect(notifications.fetched.last, 'TRAINER');

      final router = container.read(appRouterProvider);
      router.go('/trainer/messages/notifications');
      await tester.pumpAndSettle();
      expect(location(container), trainerNotificationsPath);

      router.go('/trainer/trainings');
      await tester.pumpAndSettle();
      expect(location(container), trainerTraineesPath);

      router.go('/trainer/trainings/new-cooperation');
      await tester.pumpAndSettle();
      expect(location(container), trainerNewCooperationPath);

      router.go('/trainer/trainings/trainees/c1');
      await tester.pumpAndSettle();
      expect(location(container), trainerTraineeLocation('c1'));
    });

    testWidgets('the trainer inbox names trainer kinds and opens them', (
      tester,
    ) async {
      AppNotification trainerItem(
        String id,
        String type,
        String title,
        Map<String, String> data,
      ) => AppNotification(
        id: id,
        type: type,
        role: 'TRAINER',
        subjectProfileId: null,
        title: title,
        body: 'Treść $id',
        data: data,
        createdAt: DateTime.now(),
        readAt: null,
      );
      final day = _classDay.add(const Duration(hours: 18)).toIso8601String();
      final notifications = _Notifications(
        items: [
          trainerItem('t1', 'SUBSTITUTION_AVAILABLE', 'Zastępstwo do wzięcia', {
            'requestId': 'r1',
            'eventId': 'e1',
            'startsAt': day,
          }),
          trainerItem('t2', 'TIME_OFF_APPROVED', 'Urlop zatwierdzony', {}),
          trainerItem('t3', 'CLASS_AUTO_CANCELLED', 'Zajęcia odwołane', {
            'eventId': 'e2',
            'startsAt': day,
          }),
          trainerItem('t4', 'CLASS_CHANGED', 'Zmiana sali', {
            'eventId': 'e2',
            'startsAt': day,
          }),
          trainerItem('t5', 'NEW_MESSAGE', 'Nowa wiadomość od Oli', {
            'conversationId': 'c1',
          }),
        ],
        unread: 5,
      );
      final container = await pumpApp(
        tester,
        push: _Push(),
        devices: _Devices(),
        notifications: notifications,
      );
      await tester.ensureVisible(find.text('Trener'));
      await tester.tap(find.text('Trener'));
      await tester.pumpAndSettle();
      final router = container.read(appRouterProvider);

      Future<void> openInbox() async {
        router.go(trainerNotificationsPath);
        await tester.pumpAndSettle();
      }

      await openInbox();
      // The client's inbox: the header with "Oznacz jako przeczytane".
      expect(find.byType(SubPageHeader), findsOneWidget);
      expect(find.text('Oznacz jako przeczytane'), findsOneWidget);
      expect(find.byType(Card), findsNothing);

      Color kindColor(String label) =>
          tester.widget<Text>(find.text(label)).style!.color!;
      final ct = tester.element(find.text('Zastępstwa')).ct;
      // Grey kinds; orange only for a change to the trainer's class.
      expect(kindColor('Zastępstwa'), ct.colors.muted);
      expect(kindColor('Urlopy'), ct.colors.muted);
      expect(kindColor('Wiadomość'), ct.colors.muted);
      expect(kindColor('Odwołane zajęcia'), ct.colors.orange);
      expect(kindColor('Zmiana zajęć'), ct.colors.orange);

      await tester.tap(find.text('Urlop zatwierdzony'));
      await tester.pumpAndSettle();
      expect(location(container), trainerTimeOffPath);

      await openInbox();
      await tester.tap(find.text('Zmiana sali'));
      await tester.pumpAndSettle();
      expect(location(container), trainerSchedulePath);

      await openInbox();
      await tester.tap(find.text('Zastępstwo do wzięcia'));
      await tester.pumpAndSettle();
      expect(location(container), trainerSchedulePath);
      expect(find.byType(SubstitutionOfferSheet), findsOneWidget);

      await openInbox();
      await tester.tap(find.text('Nowa wiadomość od Oli'));
      await tester.pumpAndSettle();
      expect(location(container), conversationLocation(AppRole.trainer, 'c1'));
      expect(notifications.read, containsAll(['t2', 't4', 't1', 't5']));
    });

    testWidgets(
      'an offer shows what it is, its deadline and the full text on long press',
      (tester) async {
        const body =
            'Pole dance: zajęcia w sali Duża. Potwierdź miejsce przed '
            'upływem terminu. Dodatkowa informacja od studia.';
        final starts = DateTime.now().add(const Duration(days: 2));
        final deadline = DateTime.now().add(const Duration(hours: 2));
        final notifications = _Notifications(
          items: [
            AppNotification(
              id: 'structured-offer',
              type: 'WAITLIST_PLACE_OFFERED',
              title: 'Maria: Zwolniło się miejsce',
              body: body,
              data: {
                'profileId': 'child-2',
                'eventId': 'class-1',
                'eventName': 'Pole dance',
                'eventStartsAt': starts.toIso8601String(),
                'offerExpiresAt': deadline.toIso8601String(),
              },
              createdAt: DateTime.now(),
            ),
          ],
        );
        final reads = <ClassQuery>[];
        final container = await pumpApp(
          tester,
          push: _Push(),
          devices: _Devices(),
          notifications: notifications,
          classReads: reads,
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wiadomości'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Powiadomienia'));
        await tester.pumpAndSettle();

        expect(find.text('Zwolniło się miejsce'), findsOneWidget);
        expect(find.textContaining('Potwierdź do'), findsOneWidget);
        expect(find.text(body), findsOneWidget);
        await tester.longPress(find.text(body));
        await tester.pumpAndSettle();
        expect(find.text('Pełna treść'), findsOneWidget);
        expect(find.text(body), findsNWidgets(2));
        expect(location(container), clientNotificationsPath);
        expect(notifications.read, ['structured-offer']);
        expect(reads, isEmpty);

        await tester.tap(find.text('Przejdź do zajęć'));
        await tester.pumpAndSettle();
        expect(location(container), clientClassDetailsLocation('class-1'));
        expect(reads.last.scope.profileId, 'child-2');
      },
    );

    testWidgets(
      'a studio announcement is labelled and opens its whole text in place',
      (tester) async {
        const body =
            'W czwartek ćwiczymy w Sali 2 (piętro wyżej). Godzina bez zmian.';
        final notifications = _Notifications(
          items: [
            AppNotification(
              id: 'offer',
              type: 'ANNOUNCEMENT',
              title: 'Promocja −20% na karnety',
              body: 'Karnety 20% taniej.',
              data: {'announcementId': 'a-2', 'marketing': 'true'},
              createdAt: DateTime.now(),
            ),
            AppNotification(
              id: 'room',
              type: 'ANNOUNCEMENT',
              title: 'Zmiana sali w czwartek',
              body: body,
              data: {
                'announcementId': 'a-1',
                'marketing': 'false',
                'author': 'Beata Lis',
                'audience': 'grupa Pole dance początkujący',
              },
              createdAt: DateTime.now(),
            ),
          ],
        );
        final container = await pumpApp(
          tester,
          push: _Push(),
          devices: _Devices(),
          notifications: notifications,
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wiadomości'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Powiadomienia'));
        await tester.pumpAndSettle();

        // The client's inbox labels each announcement above its title.
        expect(find.text('Oferta'), findsOneWidget);
        expect(find.text('Komunikat studia'), findsOneWidget);

        await tester.tap(find.text('Zmiana sali w czwartek'));
        await tester.pumpAndSettle();
        expect(location(container), clientNotificationsPath);
        expect(find.text('grupa Pole dance początkujący'), findsOneWidget);
        expect(find.textContaining('Beata Lis'), findsOneWidget);
        expect(find.textContaining('zgodziłeś(-aś)'), findsNothing);
        expect(notifications.read, ['room']);
        await tester.tap(find.byTooltip('Zamknij'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Promocja −20% na karnety'));
        await tester.pumpAndSettle();
        expect(find.textContaining('zgodziłeś(-aś)'), findsOneWidget);
      },
    );

    testWidgets(
      'long notifications remain usable on a narrow screen with enlarged text',
      (tester) async {
        final notifications = _Notifications(
          items: [
            AppNotification(
              id: 'long-note',
              type: 'WAITLIST_PLACE_GRANTED',
              title: 'Maria: Masz już zarezerwowane miejsce na zajęciach',
              body:
                  'Pełna informacja o rezerwacji i zasadach uczestnictwa. ' *
                  12,
              data: {
                'profileId': 'child-2',
                'eventId': 'class-1',
                'eventName':
                    'Zajęcia o bardzo długiej nazwie, poziom zaawansowany',
                'eventStartsAt': DateTime.now()
                    .add(const Duration(days: 2))
                    .toIso8601String(),
              },
              createdAt: DateTime.now(),
            ),
          ],
        );
        await pumpApp(
          tester,
          push: _Push(),
          devices: _Devices(),
          notifications: notifications,
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wiadomości'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Powiadomienia'));
        await tester.pumpAndSettle();

        await tester.binding.setSurfaceSize(const Size(320, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.longPress(
          find.text('Maria: Masz już zarezerwowane miejsce na zajęciach'),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Przejdź do zajęć'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Przejdź do zajęć').hitTestable(), findsOneWidget);
      },
    );

    testWidgets(
      'one inbox keeps announcements and pass messages after reading',
      (tester) async {
        final notifications = _Notifications(
          unread: 3,
          items: [
            for (final entry in [
              ('SEED_ANNOUNCEMENT', 'Promocja -20% na karnety'),
              ('PASS_EXPIRING', 'Karnet wkrótce wygaśnie'),
              ('PASS_LAST_ENTRY_USED', 'Wykorzystano ostatnie wejście'),
            ])
              AppNotification(
                id: entry.$1,
                type: entry.$1,
                title: entry.$2,
                body: 'Dodatkowa treść: ${entry.$2}',
                data: const {'profileId': 'child-2'},
                createdAt: DateTime.now(),
              ),
          ],
        );
        final container = await pumpApp(
          tester,
          push: _Push(allowed: false),
          devices: _Devices(),
          notifications: notifications,
        );
        await tester.tap(find.text('Anna').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wiadomości'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Powiadomienia'));
        await tester.pumpAndSettle();
        expect(find.text('Promocja -20% na karnety'), findsOneWidget);
        expect(find.text('Karnet wkrótce wygaśnie'), findsOneWidget);
        expect(find.text('Wykorzystano ostatnie wejście'), findsOneWidget);
        // The client's inbox has no explanation button.
        expect(find.byTooltip('Jak działają powiadomienia'), findsNothing);
        expect(notifications.read, isEmpty);
        // An announcement opens nothing else, so a tap shows its full text.
        await tester.tap(find.text('Promocja -20% na karnety'));
        await tester.pumpAndSettle();
        expect(find.text('Pełna treść'), findsOneWidget);
        expect(
          find.text('Dodatkowa treść: Promocja -20% na karnety'),
          findsWidgets,
        );
        expect(notifications.read, ['SEED_ANNOUNCEMENT']);
        expect(notifications.unread, 2);
        expect(location(container), clientNotificationsPath);
        await tester.tap(find.byTooltip('Zamknij'));
        await tester.pumpAndSettle();
        expect(find.text('Promocja -20% na karnety'), findsOneWidget);
        await tester.tap(find.text('Karnet wkrótce wygaśnie'));
        await tester.pumpAndSettle();
        expect(location(container), clientPassesPath);
        expect(
          (container.read(authControllerProvider) as Authenticated)
              .session
              .activeProfileId,
          'child-2',
        );
        expect(notifications.read.last, 'PASS_EXPIRING');
      },
    );

    testWidgets('a message while the app is open shows and refreshes', (
      tester,
    ) async {
      final push = _Push();
      final notifications = _Notifications();
      await pumpApp(
        tester,
        push: push,
        devices: _Devices(),
        notifications: notifications,
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();

      notifications.unread = 1;
      push.foreground.add(
        const PushMessage(
          title: 'Przypomnienie o zajęciach',
          body: 'Pole dance: dziś, godz. 18:00.',
          data: {'type': 'CLASS_REMINDER'},
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Przypomnienie o zajęciach\nPole dance: dziś, godz. 18:00.'),
        findsOneWidget,
      );
      expect(find.text('Pokaż'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ClientTabHeader),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
    });
    testWidgets('a tapped message opens its conversation in the role it '
        'concerns', (tester) async {
      final push = _Push();
      final notifications = _Notifications();
      final container = await pumpApp(
        tester,
        push: push,
        devices: _Devices(),
        notifications: notifications,
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();

      push.opened.add(
        const PushMessage(
          data: {
            'type': 'NEW_MESSAGE',
            'notificationId': 'n2',
            'conversationId': 'c1',
            'role': 'TRAINER',
          },
        ),
      );
      await tester.pumpAndSettle();

      final session =
          (container.read(authControllerProvider) as Authenticated).session;
      expect(session.activeRole, AppRole.trainer);
      expect(location(container), '/trainer/messages/chat/c1');
      expect(notifications.read, ['n2']);

      // Back from the conversation lands on the messages tab.
      container.read(appRouterProvider).pop();
      await tester.pumpAndSettle();
      expect(location(container), trainerMessagesPath);
    });

    testWidgets('a tapped class cancellation opens the schedule of the role it '
        'concerns', (tester) async {
      final push = _Push();
      final notifications = _Notifications();
      final container = await pumpApp(
        tester,
        push: push,
        devices: _Devices(),
        notifications: notifications,
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();

      push.opened.add(
        const PushMessage(
          data: {
            'type': 'CLASS_AUTO_CANCELLED',
            'notificationId': 'n5',
            'eventId': 'e1',
            'role': 'TRAINER',
          },
        ),
      );
      await tester.pumpAndSettle();

      final session =
          (container.read(authControllerProvider) as Authenticated).session;
      expect(session.activeRole, AppRole.trainer);
      expect(location(container), trainerSchedulePath);
      expect(notifications.read, ['n5']);
    });

    testWidgets('a tapped class change opens the class over its day', (
      tester,
    ) async {
      final push = _Push();
      final container = await pumpApp(
        tester,
        push: push,
        devices: _Devices(),
        notifications: _Notifications(),
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();

      push.opened.add(
        const PushMessage(
          data: {
            'type': 'CLASS_CHANGED',
            'notificationId': 'n8',
            'eventId': 'e2',
            'role': 'TRAINER',
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(location(container), trainerSchedulePath);
      expect(find.byType(TrainerClassSheet), findsOneWidget);
      expect(
        tester.widget<CalendarStrip>(find.byType(CalendarStrip)).selected,
        _classDay,
      );
    });

    testWidgets('a tapped substitution decision opens the schedule for the '
        'trainer who asked and the substitution for the candidate', (
      tester,
    ) async {
      final push = _Push();
      final notifications = _Notifications();
      final container = await pumpApp(
        tester,
        push: push,
        devices: _Devices(),
        notifications: notifications,
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();

      push.opened.add(
        const PushMessage(
          data: {
            'type': 'SUBSTITUTION_COVERED',
            'notificationId': 'n6',
            'requestId': 'r1',
            'eventId': 'e1',
            'role': 'TRAINER',
          },
        ),
      );
      await tester.pumpAndSettle();

      final session =
          (container.read(authControllerProvider) as Authenticated).session;
      expect(session.activeRole, AppRole.trainer);
      expect(location(container), trainerSchedulePath);

      push.opened.add(
        const PushMessage(
          data: {
            'type': 'SUBSTITUTION_CLAIM_REJECTED',
            'notificationId': 'n7',
            'requestId': 'r1',
            'eventId': 'e1',
            'role': 'TRAINER',
            'candidate': 'true',
          },
        ),
      );
      await tester.pumpAndSettle();
      // The offer opens over the schedule, which drops it from the location.
      expect(location(container), trainerSchedulePath);
      expect(find.byType(SubstitutionOfferSheet), findsOneWidget);
      expect(find.text('Zastępstwo do przejęcia'), findsOneWidget);
      expect(find.text('Niezaakceptowane'), findsOneWidget);
      expect(notifications.read, ['n6', 'n7']);
    });

    testWidgets('an old link to the substitutions opens the offer over the '
        'schedule', (tester) async {
      final container = await pumpApp(
        tester,
        push: _Push(),
        devices: _Devices(),
        notifications: _Notifications(),
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();
      final session =
          (container.read(authControllerProvider) as Authenticated).session;
      container
          .read(authControllerProvider.notifier)
          .choose(session.choices.firstWhere((c) => c.role == AppRole.trainer));
      await tester.pumpAndSettle();

      container
          .read(appRouterProvider)
          .go('$trainerSubstitutionsPath?request=r2');
      await tester.pumpAndSettle();
      expect(location(container), trainerSchedulePath);
      expect(
        tester
            .widget<SubstitutionOfferSheet>(find.byType(SubstitutionOfferSheet))
            .id,
        'r2',
      );

      // Without an offer it is the schedule of today.
      Navigator.of(tester.element(find.byType(SubstitutionOfferSheet))).pop();
      await tester.pumpAndSettle();
      container.read(appRouterProvider).go(trainerSubstitutionsPath);
      await tester.pumpAndSettle();
      expect(location(container), trainerSchedulePath);
      expect(find.byType(SubstitutionOfferSheet), findsNothing);
    });

    testWidgets('a message in the conversation on screen refreshes it without '
        'a banner', (tester) async {
      final push = _Push();
      final notifications = _Notifications();
      final container = await pumpApp(
        tester,
        push: push,
        devices: _Devices(),
        notifications: notifications,
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();
      final open = container.read(openConversationProvider)..id = 'c1';
      final arrived = <String>[];
      final subscription = open.arrived.listen(arrived.add);
      addTearDown(subscription.cancel);

      push.foreground.add(
        const PushMessage(
          title: 'Anna Wiśniewska',
          body: 'Weźcie wodę i ręcznik.',
          data: {
            'type': 'NEW_MESSAGE',
            'notificationId': 'n3',
            'conversationId': 'c1',
            'role': 'CLIENT',
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(arrived, ['c1']);
      expect(find.text('Pokaż'), findsNothing);
      expect(notifications.read, ['n3']);

      // A message in another conversation is shown as usual.
      push.foreground.add(
        const PushMessage(
          title: 'Pole dance · Anna Wiśniewska',
          body: 'Zmiana sali na 2.',
          data: {
            'type': 'NEW_MESSAGE',
            'notificationId': 'n4',
            'conversationId': 'c2',
            'role': 'CLIENT',
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(arrived, ['c1']);
      expect(
        find.text('Pole dance · Anna Wiśniewska\nZmiana sali na 2.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Pokaż'));
      await tester.pumpAndSettle();
      expect(location(container), '/client/messages/chat/c2');
      expect(notifications.read, ['n3', 'n4']);
    });

    testWidgets('the messages tab counts messages, the bell notifications', (
      tester,
    ) async {
      // Three unread messages; two notifications: one about them, one other.
      final notifications = _Notifications(unread: 2)..unreadAboutMessages = 1;
      await pumpApp(
        tester,
        push: _Push(),
        devices: _Devices(),
        notifications: notifications,
        unreadMessages: 3,
      );
      await tester.tap(find.text('Anna').first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(AppNavBar), matching: find.text('3')),
        findsOneWidget,
      );

      await tester.tap(find.text('Wiadomości'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ClientTabHeader),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
    });
  });
}
