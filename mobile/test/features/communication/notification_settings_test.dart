import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/core/push/notification_permission.dart';
import 'package:mobile/features/communication/data/notification_preferences_api.dart';
import 'package:mobile/features/communication/presentation/notification_settings_screen.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

const _client = Session(
  accountId: 'karolina',
  displayName: 'Karolina Szymańska',
  roles: [AppRole.client, AppRole.trainer],
  activeRole: AppRole.client,
  staffProfileId: 'staff-1',
  profiles: [Profile(id: 'self', displayName: 'Karolina', isChild: false)],
  activeProfileId: 'self',
);

const _trainer = Session(
  accountId: 'karolina',
  displayName: 'Karolina Szymańska',
  roles: [AppRole.client, AppRole.trainer],
  activeRole: AppRole.trainer,
  staffProfileId: 'staff-1',
  profiles: [Profile(id: 'self', displayName: 'Karolina', isChild: false)],
  activeProfileId: 'self',
);

class _SignedIn extends AuthController {
  _SignedIn(this.session);

  final Session session;

  @override
  AuthState build() => Authenticated(session);
}

const _clientTypes = [
  'CLASS_REMINDER',
  'CLASS_CHANGED',
  'CLASS_CANCELLED',
  'WAITLIST_PLACE_OFFERED',
  'WAITLIST_PLACE_GRANTED',
  'CLASS_BOOKING_OPENED',
  'PASS_EXPIRING',
  'PASS_LAST_ENTRY_USED',
  'NEW_MESSAGE',
  'ANNOUNCEMENT',
];

const _trainerTypes = [
  'CLASS_CHANGED',
  'CLASS_CANCELLED',
  'CLASS_AUTO_CANCELLED',
  'SUBSTITUTION_AVAILABLE',
  'SUBSTITUTION_COVERED',
  'SUBSTITUTION_ASSIGNED',
  'SUBSTITUTION_CLAIM_REJECTED',
  'SUBSTITUTION_CLOSED',
  'TIME_OFF_APPROVED',
  'TIME_OFF_REJECTED',
  'TIME_OFF_CANCELLED',
  'NEW_MESSAGE',
  'ANNOUNCEMENT',
];

/// Keeps preferences per role in memory and records what the screen sends.
class _FakeApi implements NotificationPreferencesApi {
  _FakeApi({List<String> clientTypes = _clientTypes}) {
    for (final type in clientTypes) {
      _items['CLIENT']![type] = NotificationPreference(
        type: type,
        push: true,
        inApp: true,
        leadTimesMinutes: type == 'CLASS_REMINDER'
            ? const [1440, 120]
            : const [],
      );
    }
    for (final type in _trainerTypes) {
      _items['TRAINER']![type] = NotificationPreference(
        type: type,
        push: true,
        inApp: true,
      );
    }
  }

  final Map<String, Map<String, NotificationPreference>> _items = {
    'CLIENT': {},
    'TRAINER': {},
  };
  final List<String> calls = [];
  bool failUpdate = false;

  NotificationPreference item(String role, String type) => _items[role]![type]!;

  @override
  Future<List<NotificationPreference>> fetch(String role) async {
    calls.add('get $role');
    return _items[role]!.values.toList();
  }

  @override
  Future<List<NotificationPreference>> update(
    String role,
    List<NotificationPreference> changes,
  ) async {
    calls.add(
      'put $role ${changes.map((c) => '${c.type}:${c.push}/${c.inApp}').join(',')}',
    );
    if (failUpdate) {
      throw const ApiException(statusCode: 500, message: 'error');
    }
    for (final change in changes) {
      _items[role]![change.type] = change;
    }
    return _items[role]!.values.toList();
  }
}

class _Blocked implements NotificationPermission {
  int opened = 0;

  @override
  Future<bool> blocked() async => true;

  @override
  bool get canOpenSettings => true;

  @override
  Future<void> openSettings() async => opened++;
}

Future<void> _pump(
  WidgetTester tester,
  _FakeApi api, {
  Session session = _client,
  NotificationPermission permission = const NoNotificationPermission(),
  ThemeData? theme,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() => _SignedIn(session)),
        notificationPreferencesApiProvider.overrideWithValue(api),
        notificationPermissionProvider.overrideWithValue(permission),
      ],
      child: MaterialApp(
        theme: theme,
        locale: const Locale('pl'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const NotificationSettingsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The switch of a row, by the row's first type.
Finder _phone(String type) => find.byKey(Key('push-$type'));
Finder _app(String type) => find.byKey(Key('app-$type'));

void main() {
  testWidgets('a client sees the kinds of notifications in groups', (
    tester,
  ) async {
    final api = _FakeApi();
    await _pump(tester, api);

    expect(api.calls, ['get CLIENT']);
    expect(find.text('Telefon'), findsOneWidget);
    expect(find.text('Aplikacja'), findsOneWidget);
    for (final text in [
      'ZAJĘCIA',
      'Przypomnienie przed zajęciami',
      '24 godz. i 2 godz. przed',
      'Zmiany i odwołania',
      'Lista rezerwowa',
      'Otwarte zapisy',
      'KARNETY',
      'Koniec ważności i ostatnie wejście',
      'WIADOMOŚCI I STUDIO',
      'Nowe wiadomości',
      'Ogłoszenia studia',
      'Oferty tylko ze zgodą marketingową',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Zastępstwa'), findsNothing);
    expect(find.byType(AppSwitch), findsNWidgets(14));
    expect(
      find.bySemanticsLabel('Nowe wiadomości: na ekranie telefonu'),
      findsOneWidget,
    );
  });

  testWidgets('a trainer sees their own kinds and their own settings', (
    tester,
  ) async {
    final api = _FakeApi();
    await _pump(tester, api, session: _trainer);

    expect(api.calls, ['get TRAINER']);
    for (final text in [
      'Także odwołanie z braku chętnych',
      'Dostępne zastępstwa',
      'Decyzje o zastępstwach',
      'URLOPY',
      'Decyzje o urlopach',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Przypomnienie przed zajęciami'), findsNothing);
    expect(find.text('Oferty tylko ze zgodą marketingową'), findsNothing);
  });

  testWidgets('switching off the phone saves every type of the row', (
    tester,
  ) async {
    final api = _FakeApi();
    await _pump(tester, api);

    await tester.tap(_phone('CLASS_CHANGED'));
    await tester.pumpAndSettle();

    expect(
      api.calls.last,
      'put CLIENT CLASS_CHANGED:false/true,CLASS_CANCELLED:false/true',
    );
    expect(api.item('CLIENT', 'CLASS_CANCELLED').push, isFalse);
    expect(find.text('Zapisano'), findsOneWidget);
    final phone = tester.widget<AppSwitch>(_phone('CLASS_CHANGED'));
    expect(phone.value, isFalse);
  });

  testWidgets('undo brings back the previous setting', (tester) async {
    final api = _FakeApi();
    await _pump(tester, api);

    await tester.tap(_app('NEW_MESSAGE'));
    await tester.pumpAndSettle();
    expect(api.item('CLIENT', 'NEW_MESSAGE').inApp, isFalse);

    await tester.tap(find.text('Cofnij'));
    await tester.pumpAndSettle();

    expect(api.calls.last, 'put CLIENT NEW_MESSAGE:true/true');
    expect(api.item('CLIENT', 'NEW_MESSAGE').inApp, isTrue);
  });

  testWidgets('with both switched off the row says it never comes', (
    tester,
  ) async {
    final api = _FakeApi();
    await _pump(tester, api);

    await tester.tap(_phone('CLASS_BOOKING_OPENED'));
    await tester.pumpAndSettle();
    await tester.tap(_app('CLASS_BOOKING_OPENED'));
    await tester.pumpAndSettle();

    expect(api.calls.last, 'put CLIENT CLASS_BOOKING_OPENED:false/false');
    expect(find.text('Wyłączone: nie dostaniesz ich wcale'), findsOneWidget);
    expect(find.text('Zajęcia, które obserwujesz'), findsNothing);
  });

  testWidgets('a failed save puts the switch back', (tester) async {
    final api = _FakeApi()..failUpdate = true;
    await _pump(tester, api);

    await tester.tap(_phone('WAITLIST_PLACE_OFFERED'));
    await tester.pumpAndSettle();

    expect(
      find.text('Nie udało się zapisać zmiany. Spróbuj ponownie.'),
      findsOneWidget,
    );
    expect(api.item('CLIENT', 'WAITLIST_PLACE_OFFERED').push, isTrue);
    final switches = tester.widgetList<AppSwitch>(find.byType(AppSwitch));
    expect(switches.every((s) => s.value), isTrue);
  });

  testWidgets('types the studio does not send are left out', (tester) async {
    final api = _FakeApi(
      clientTypes: [
        for (final type in _clientTypes)
          if (type != 'CLASS_BOOKING_OPENED' &&
              type != 'PASS_EXPIRING' &&
              type != 'PASS_LAST_ENTRY_USED')
            type,
      ],
    );
    await _pump(tester, api);

    expect(find.text('Otwarte zapisy'), findsNothing);
    expect(find.text('KARNETY'), findsNothing);
    expect(find.byType(AppSwitch), findsNWidgets(10));
  });

  testWidgets('tells when the phone blocks the app and opens its settings', (
    tester,
  ) async {
    final permission = _Blocked();
    await _pump(tester, _FakeApi(), permission: permission);

    expect(
      find.text('Telefon blokuje powiadomienia aplikacji'),
      findsOneWidget,
    );
    await tester.tap(find.text('Otwórz ustawienia telefonu'));
    expect(permission.opened, 1);
  });

  group('in the client app', () {
    Future<void> pumpClient(
      WidgetTester tester,
      _FakeApi api, {
      NotificationPermission permission = const NoNotificationPermission(),
    }) => _pump(
      tester,
      api,
      permission: permission,
      theme: buildClientTheme(Brightness.light),
    );

    testWidgets('the rows have client switches under one header', (
      tester,
    ) async {
      final api = _FakeApi();
      await pumpClient(tester, api);

      // "‹ Profil" above the large title.
      final header = find.byType(SubPageHeader);
      expect(
        find.descendant(of: header, matching: find.text('Profil')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: header, matching: find.text('Powiadomienia')),
        findsOneWidget,
      );
      expect(find.text('Telefon'), findsOneWidget);
      expect(find.text('Aplikacja'), findsOneWidget);
      expect(find.byType(SectionLabel), findsNWidgets(3));
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(AppSwitch), findsNWidgets(14));
      expect(
        find.bySemanticsLabel('Nowe wiadomości: na ekranie telefonu'),
        findsOneWidget,
      );

      await tester.tap(_phone('CLASS_BOOKING_OPENED'));
      await tester.pumpAndSettle();
      await tester.tap(_app('CLASS_BOOKING_OPENED'));
      await tester.pumpAndSettle();
      expect(api.calls.last, 'put CLIENT CLASS_BOOKING_OPENED:false/false');
      expect(find.text('Wyłączone: nie dostaniesz ich wcale'), findsOneWidget);
      expect(
        tester.widget<AppSwitch>(_app('CLASS_BOOKING_OPENED')).value,
        isFalse,
      );
    });

    testWidgets('a blocked phone shows an orange strip with the way out', (
      tester,
    ) async {
      final permission = _Blocked();
      final api = _FakeApi();
      await pumpClient(tester, api, permission: permission);

      expect(find.byKey(const Key('notifications-blocked')), findsOneWidget);
      // The phone column is dimmed but still saves; the app column is not.
      final dimmed = tester.widget<Opacity>(
        find.byKey(const Key('push-opacity-CLASS_REMINDER')),
      );
      expect(dimmed.opacity, lessThan(1));
      await tester.tap(_phone('CLASS_REMINDER'));
      await tester.pumpAndSettle();
      expect(api.calls.last, 'put CLIENT CLASS_REMINDER:false/true');
      expect(
        find.ancestor(
          of: _app('CLASS_REMINDER'),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      expect(
        find.text('Telefon blokuje powiadomienia aplikacji'),
        findsOneWidget,
      );
      await tester.tap(find.text('Otwórz ustawienia telefonu'));
      expect(permission.opened, 1);
    });
  });

  test('lead times read as days, hours and minutes', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('pl'));
    expect(leadTimesLabel(l10n, [1440, 120]), '24 godz. i 2 godz.');
    expect(leadTimesLabel(l10n, [2880]), '2 dni');
    expect(leadTimesLabel(l10n, [4320, 90, 30]), '3 dni, 90 min i 30 min');
    expect(leadTimesLabel(l10n, [120]), '2 godz.');
  });
}
