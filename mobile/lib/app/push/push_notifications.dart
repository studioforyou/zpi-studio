import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/push/push_device.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/push/push_messaging.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/communication/data/notifications_api.dart';
import 'package:mobile/features/communication/data/open_conversation.dart';
import 'package:mobile/features/communication/presentation/messages_screen.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

/// The notification type of a new message in a conversation.
const newMessageType = 'NEW_MESSAGE';

/// Shows push messages that arrive while the app is open.
final notificationMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Connects push notifications with the app: registers the device when an
/// account signs in, opens the related screen when a notification is tapped
/// and refreshes the inbox when one arrives.
class PushNotifications {
  PushNotifications(this._ref);

  final Ref _ref;
  final _subscriptions = <StreamSubscription<Object?>>[];
  String? _accountId;
  Map<String, String>? _pending;

  void _start() {
    final messaging = _ref.read(pushMessagingProvider);
    _subscriptions
      ..add(messaging.onOpened.listen((message) => open(message.data)))
      ..add(messaging.onForegroundMessage.listen(_showInApp));
    unawaited(
      messaging
          .initialMessage()
          .then((message) {
            if (message != null) open(message.data);
          })
          .catchError((Object _) {}),
    );
  }

  void _onAuth(AuthState state) {
    switch (state) {
      case Authenticated(:final session, :final choosingRole):
        if (_accountId != session.accountId) {
          _accountId = session.accountId;
          unawaited(_ref.read(pushDeviceProvider).register());
        }
        final pending = _pending;
        if (!choosingRole && pending != null) {
          _pending = null;
          open(pending);
        }
      case Unauthenticated():
        _accountId = null;
      case AuthRestoring():
        break;
    }
  }

  /// The client screen each notification type opens, for the participant in
  /// its `profileId`. Other types open the notifications screen.
  static const _clientPaths = {
    'CLASS_REMINDER': clientReservationsPath,
    'CLASS_CHANGED': clientSchedulePath,
    'CLASS_CANCELLED': clientReservationsPath,
    'PASS_EXPIRING': clientPassesPath,
    'PASS_LAST_ENTRY_USED': clientPassesPath,
  };

  /// Notification types reminding to buy the next pass; with a `passId` they
  /// open the renewal of that pass.
  static const _passRenewalTypes = {'PASS_EXPIRING', 'PASS_LAST_ENTRY_USED'};

  /// A decision on a time off opens "Moje urlopy".
  static const _trainerPaths = {
    'TIME_OFF_APPROVED': trainerTimeOffPath,
    'TIME_OFF_REJECTED': trainerTimeOffPath,
    'TIME_OFF_CANCELLED': trainerTimeOffPath,
  };

  /// Notification types about a class a trainer runs; with the role
  /// `TRAINER` they open the trainer's schedule on the day of the class, with
  /// its sheet when the `eventId` is given. A decision on a substitution the
  /// trainer asked for belongs here too: the class stays in, or leaves, their
  /// schedule.
  static const _trainerScheduleTypes = {
    'CLASS_CHANGED',
    'CLASS_CANCELLED',
    'CLASS_AUTO_CANCELLED',
    'SUBSTITUTION_COVERED',
    'SUBSTITUTION_CLOSED',
  };

  /// Notification types about a substitution the trainer may take or has
  /// claimed; they open the trainer's schedule on its day with the offer
  /// (`requestId`), or else the class (`eventId`), over it.
  static const _substitutionOfferTypes = {
    'SUBSTITUTION_AVAILABLE',
    'SUBSTITUTION_ASSIGNED',
    'SUBSTITUTION_CLAIM_REJECTED',
  };

  /// The day a notification is about, from its `startsAt` or `date`.
  static DateTime? _day(Map<String, String> data) =>
      linkDay(data['startsAt']) ?? linkDay(data['date']);

  /// Opens what a notification is about (its `data`) and marks it read. A
  /// notification tapped before the session is ready opens once it is.
  void open(Map<String, String> data) {
    final auth = _ref.read(authControllerProvider);
    if (auth is! Authenticated || auth.choosingRole) {
      _pending = data;
      return;
    }
    final notificationId = data['notificationId'];
    if (notificationId != null) unawaited(markRead(notificationId));

    final session = auth.session;
    final router = _ref.read(appRouterProvider);
    if (_substitutionOfferTypes.contains(data['type']) &&
        session.roles.contains(AppRole.trainer)) {
      if (session.activeRole != AppRole.trainer) {
        final choice = session.choices
            .where((c) => c.role == AppRole.trainer)
            .firstOrNull;
        if (choice != null) {
          _ref.read(authControllerProvider.notifier).choose(choice);
        }
      }
      final offerId = data['requestId'];
      router.go(
        trainerScheduleLocation(
          day: _day(data),
          offerId: offerId,
          eventId: offerId == null || offerId.isEmpty ? data['eventId'] : null,
        ),
      );
      return;
    }
    final conversationId = data['conversationId'];
    if (data['type'] == newMessageType && conversationId != null) {
      _openConversation(session, conversationId, data['role']);
      return;
    }
    if ((data['type'] == 'WAITLIST_PLACE_OFFERED' ||
            data['type'] == 'WAITLIST_PLACE_GRANTED' ||
            data['type'] == 'CLASS_BOOKING_OPENED') &&
        session.roles.contains(AppRole.client)) {
      final eventId = data['eventId'];
      final choice = session.choices
          .where(
            (choice) =>
                choice.role == AppRole.client &&
                choice.profile?.id == data['profileId'],
          )
          .firstOrNull;
      if (choice == null || eventId == null || eventId.isEmpty) {
        router.go(
          session.activeRole == AppRole.client
              ? clientNotificationsPath
              : trainerNotificationsPath,
        );
        return;
      }
      if (session.activeRole != AppRole.client ||
          session.activeProfileId != choice.profile?.id) {
        _ref.read(authControllerProvider.notifier).choose(choice);
      }
      router.go(clientClassDetailsLocation(eventId));
      return;
    }
    if (_trainerScheduleTypes.contains(data['type']) &&
        data['role'] == AppRole.trainer.apiValue &&
        session.roles.contains(AppRole.trainer)) {
      if (session.activeRole != AppRole.trainer) {
        final choice = session.choices
            .where((choice) => choice.role == AppRole.trainer)
            .firstOrNull;
        if (choice != null) {
          _ref.read(authControllerProvider.notifier).choose(choice);
        }
      }
      router.go(
        trainerScheduleLocation(day: _day(data), eventId: data['eventId']),
      );
      return;
    }
    final clientPath = _clientPaths[data['type']];
    if (clientPath != null && session.roles.contains(AppRole.client)) {
      // A notification about a child opens the child's screen.
      final choice = session.choices
          .where(
            (choice) =>
                choice.role == AppRole.client &&
                choice.profile?.id == data['profileId'],
          )
          .firstOrNull;
      if (choice != null &&
          (session.activeRole != AppRole.client ||
              session.activeProfileId != choice.profile?.id)) {
        _ref.read(authControllerProvider.notifier).choose(choice);
      }
      final passId = data['passId'];
      router.go(
        _passRenewalTypes.contains(data['type']) &&
                passId != null &&
                passId.isNotEmpty
            ? clientPassRenewalLocation(passId)
            : clientPath,
      );
      return;
    }
    final trainerPath = _trainerPaths[data['type']];
    if (trainerPath != null && session.activeRole == AppRole.trainer) {
      router.go(trainerPath);
      return;
    }
    router.go(
      session.activeRole == AppRole.client
          ? clientNotificationsPath
          : trainerNotificationsPath,
    );
  }

  /// Opens a conversation in the role the message concerns, above that
  /// role's messages tab.
  void _openConversation(
    Session session,
    String conversationId,
    String? roleCode,
  ) {
    var role = session.activeRole;
    final concerned = AppRole.fromApi(roleCode ?? '');
    if (concerned != null &&
        concerned != role &&
        session.roles.contains(concerned)) {
      // Conversations belong to the account: a client reads them in their own
      // profile rather than a child's.
      final choices = session.choices.where((c) => c.role == concerned);
      final choice =
          choices.where((c) => !(c.profile?.isChild ?? false)).firstOrNull ??
          choices.firstOrNull;
      if (choice != null) {
        _ref.read(authControllerProvider.notifier).choose(choice);
        role = concerned;
      }
    }
    final open = _ref.read(openConversationProvider);
    if (open.id == conversationId && role == session.activeRole) {
      open.messageArrived(conversationId);
      return;
    }
    final router = _ref.read(appRouterProvider)
      ..go(role == AppRole.client ? clientMessagesPath : trainerMessagesPath);
    unawaited(router.push(conversationLocation(role, conversationId)));
  }

  /// Reloads the inbox and the unread badge.
  void refresh() {
    _ref
      ..invalidate(inboxProvider)
      ..invalidate(unreadCountProvider);
  }

  Future<void> markRead(String notificationId) async {
    try {
      await _ref.read(notificationsApiProvider).markRead(notificationId);
    } catch (_) {
      // Stays unread; the inbox can mark it later.
    }
    refresh();
  }

  void _showInApp(PushMessage message) {
    refresh();
    final conversationId = message.data['conversationId'];
    if (message.data['type'] == newMessageType && conversationId != null) {
      _ref
        ..invalidate(conversationsProvider)
        ..invalidate(unreadMessagesProvider);
      // The conversation on screen shows the message itself.
      final open = _ref.read(openConversationProvider);
      if (open.id == conversationId) {
        open.messageArrived(conversationId);
        final notificationId = message.data['notificationId'];
        if (notificationId != null) unawaited(markRead(notificationId));
        return;
      }
    }
    final messenger = notificationMessengerKey.currentState;
    final text = [
      message.title,
      message.body,
    ].whereType<String>().where((part) => part.isNotEmpty).join('\n');
    if (messenger == null || text.isEmpty) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(
          label: AppLocalizations.of(messenger.context).notificationsShow,
          onPressed: () => open(message.data),
        ),
      ),
    );
  }

  void _dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
  }
}

final pushNotificationsProvider = Provider<PushNotifications>((ref) {
  final notifications = PushNotifications(ref).._start();
  ref.listen(
    authControllerProvider,
    (_, state) => notifications._onAuth(state),
    fireImmediately: true,
  );
  ref.onDispose(notifications._dispose);
  return notifications;
});

/// Whether opening a client notification with [data] leads to another screen
/// (a class, a conversation, the passes) rather than back to the inbox.
bool clientNotificationOpensScreen(Map<String, String> data) {
  final type = data['type'];
  if (type == newMessageType) return data['conversationId'] != null;
  if (type == 'WAITLIST_PLACE_OFFERED' || type == 'WAITLIST_PLACE_GRANTED') {
    return data['eventId']?.isNotEmpty ?? false;
  }
  return PushNotifications._clientPaths.containsKey(type);
}

/// Whether opening a notification with [data] leads to another screen rather
/// than back to the inbox; for the [trainer], their schedule, time off and
/// conversations.
bool notificationOpensScreen(
  Map<String, String> data, {
  required bool trainer,
}) {
  if (!trainer) return clientNotificationOpensScreen(data);
  final type = data['type'];
  if (type == newMessageType) return data['conversationId'] != null;
  return PushNotifications._substitutionOfferTypes.contains(type) ||
      PushNotifications._trainerScheduleTypes.contains(type) ||
      PushNotifications._trainerPaths.containsKey(type);
}
