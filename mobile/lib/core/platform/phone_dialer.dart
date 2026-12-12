import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the phone's dialer with a number typed in, without calling. Hidden
/// behind an interface for tests.
abstract interface class PhoneDialer {
  /// Whether [dial] can open the dialer on this platform.
  bool get canDial;

  /// Opens the dialer with [number]; throws when the phone cannot.
  Future<void> dial(String number);
}

/// The dialer of the Android `MainActivity`.
class PlatformPhoneDialer implements PhoneDialer {
  const PlatformPhoneDialer();

  static const _channel = MethodChannel('pl.studioforyou.mobile/settings');

  @override
  bool get canDial =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> dial(String number) =>
      _channel.invokeMethod<void>('dial', {'number': number});
}

final phoneDialerProvider = Provider<PhoneDialer>(
  (ref) => const PlatformPhoneDialer(),
);
