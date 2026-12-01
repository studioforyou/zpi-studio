import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the phone lets this app show notifications, and the way to its
/// notification settings. Hidden behind an interface for tests.
abstract interface class NotificationPermission {
  /// `true` when the person blocked the app's notifications in the phone's
  /// settings; `false` when they are allowed or it cannot be told.
  Future<bool> blocked();

  /// Whether [openSettings] can open the app's notification settings here.
  bool get canOpenSettings;

  /// Opens the phone's notification settings of this app.
  Future<void> openSettings();
}

class FirebaseNotificationPermission implements NotificationPermission {
  FirebaseNotificationPermission([FirebaseMessaging? messaging])
    : _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;

  /// Implemented in the Android `MainActivity`.
  static const _channel = MethodChannel('pl.studioforyou.mobile/settings');

  @override
  Future<bool> blocked() async {
    final settings = await _messaging.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.denied;
  }

  @override
  bool get canOpenSettings => defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> openSettings() =>
      _channel.invokeMethod<void>('openNotificationSettings');
}

/// No push channel, e.g. in widget tests: never blocked, nothing to open.
class NoNotificationPermission implements NotificationPermission {
  const NoNotificationPermission();

  @override
  Future<bool> blocked() async => false;

  @override
  bool get canOpenSettings => false;

  @override
  Future<void> openSettings() async {}
}

final notificationPermissionProvider = Provider<NotificationPermission>((ref) {
  try {
    if (Firebase.apps.isNotEmpty) return FirebaseNotificationPermission();
  } catch (_) {
    // Firebase is not available on this platform or in this test.
  }
  return const NoNotificationPermission();
});

/// Read again when the app comes back from the phone's settings.
final notificationsBlockedProvider = FutureProvider.autoDispose<bool>((
  ref,
) async {
  try {
    return await ref.watch(notificationPermissionProvider).blocked();
  } catch (_) {
    return false;
  }
});
