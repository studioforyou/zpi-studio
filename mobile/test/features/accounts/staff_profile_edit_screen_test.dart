import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';
import 'package:mobile/features/schedule/data/series_changes.dart';
import 'package:mobile/app/app.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_repository.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/network/dio_provider.dart';
import 'package:mobile/features/accounts/data/staff_profile_api.dart';
import 'package:mobile/features/accounts/presentation/staff_profile_edit_screen.dart';
import 'package:mobile/features/communication/data/notifications_api.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/schedule_service_types.dart';

const _session = Session(
  accountId: 'account-1',
  displayName: 'Client Name',
  roles: [AppRole.client, AppRole.trainer],
  activeRole: AppRole.trainer,
  staffProfileId: 'staff-1',
  profiles: [
    Profile(id: 'self', displayName: 'Client Name', isChild: false),
    Profile(id: 'child', displayName: 'Child Name', isChild: true),
  ],
  activeProfileId: 'child',
);

class _SignedInRepository implements AuthRepository {
  @override
  Future<Session?> restore() async => _session;

  @override
  Future<Session> login({
    required String email,
    required String password,
  }) async => _session;

  @override
  Future<void> logout() async {}

  @override
  Future<void> sendPasswordReset(String email) async {}
}

class _ProfileAdapter implements HttpClientAdapter {
  int fetchStatus = 200;
  int saveStatus = 200;
  int fetchCount = 0;
  final patches = <Map<String, dynamic>>[];

  /// Patches of other profiles, by path.
  final otherPatches = <String, Map<String, dynamic>>{};
  Completer<ResponseBody>? pendingFetch;
  Completer<ResponseBody>? pendingSave;
  Map<String, dynamic> profile = {
    'id': 'staff-1',
    'firstName': 'Anna',
    'lastName': 'Nowak',
    'phone': '123456789',
  };

  ResponseBody response(int status) => ResponseBody.fromString(
    jsonEncode(status == 200 ? profile : {'code': 'REQUEST_FAILED'}),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // The trainer shell opens on the schedule tab.
    if (options.path == ownScheduleEventsPath ||
        options.path == scheduleServiceTypesPath ||
        options.path.startsWith('/api/v1/me/substitution-')) {
      return ResponseBody.fromString(
        jsonEncode({'items': []}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.method == 'GET') {
      fetchCount++;
      if (pendingFetch != null) {
        return pendingFetch!.future;
      }
      return response(fetchStatus);
    }
    final patch = Map<String, dynamic>.from(options.data as Map);
    if (options.path != staffProfilePath) {
      otherPatches[options.path] = patch;
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'self',
          'kind': 'ADULT',
          'firstName': 'Client',
          'lastName': 'Name',
          'phone': null,
          ...patch,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    patches.add(patch);
    if (saveStatus == 200) {
      profile = {...profile, ...patch};
    }
    if (pendingSave != null) {
      return pendingSave!.future;
    }
    return response(saveStatus);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _ProfileAdapter adapter;
  late Dio dio;

  setUp(() {
    adapter = _ProfileAdapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() => dio.close(force: true));

  Future<void> openEditor(WidgetTester tester, {bool settle = true}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          unreadMessagesProvider.overrideWith(
            (ref, accountId) => Stream.value(0),
          ),
          authRepositoryProvider.overrideWithValue(_SignedInRepository()),
          dioProvider.overrideWithValue(dio),
          // The schedule tab's number asks for changes; series_change_test covers it.
          scheduleChangesProvider.overrideWith(
            (ref, owner) => Stream.value([]),
          ),
          unreadCountProvider.overrideWith(
            (ref, scope) async => UnreadNotifications.none,
          ),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    // The account has several choices, so the role picker comes first.
    await tester.ensureVisible(find.text('Trener'));
    await tester.tap(find.text('Trener'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppNavBar),
        matching: find.text('Profil'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dane osobowe'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Finder field(int index) => find.byType(TextFormField).at(index);

  /// Saves; acknowledges the notice about a name copied to the account's
  /// customer profile and, when asked about the phone, keeps the customer
  /// profile's phone unless [bothProfiles].
  Future<void> save(WidgetTester tester, {bool bothProfiles = false}) async {
    await tester.ensureVisible(find.byKey(const Key('staffProfileSave')));
    await tester.tap(find.byKey(const Key('staffProfileSave')));
    await tester.pumpAndSettle();
    if (find.text('OK').evaluate().isNotEmpty) {
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
    final answer = find.text(bothProfiles ? 'Oba profile' : 'Tylko ten profil');
    if (answer.evaluate().isNotEmpty) {
      await tester.tap(answer);
      await tester.pumpAndSettle();
    }
  }

  testWidgets(
    'loads current values and saves without replacing customer data',
    (tester) async {
      await openEditor(tester);
      expect(find.text('Anna'), findsOneWidget);
      expect(find.text('Nowak'), findsOneWidget);
      expect(find.text('123456789'), findsOneWidget);

      await tester.enterText(field(0), ' Maria ');
      await tester.enterText(field(1), ' Kowalska ');
      await tester.enterText(field(2), '   ');
      await save(tester);

      expect(adapter.patches, [
        {'firstName': 'Maria', 'lastName': 'Kowalska', 'phone': null},
      ]);
      // The new name goes to the customer profile too, the phone does not.
      expect(adapter.otherPatches, {
        '/api/v1/me/customer-profiles/self': {
          'firstName': 'Maria',
          'lastName': 'Kowalska',
        },
      });
      expect(find.byType(StaffProfileEditScreen), findsNothing);
      // In the banner and, with no phone, under "Dane osobowe".
      expect(find.text('Maria Kowalska'), findsNWidgets(2));
      expect(find.text('Zmiany zostały zapisane.'), findsOneWidget);

      final context = tester.element(find.byType(AppNavBar));
      final container = ProviderScope.containerOf(context);
      final session =
          (container.read(authControllerProvider) as Authenticated).session;
      expect(session.activeRole, AppRole.trainer);
      expect(session.activeProfileId, 'child');
      expect(session.displayName, 'Maria Kowalska');
      expect(session.profiles.map((profile) => profile.displayName), [
        'Maria Kowalska',
        'Child Name',
      ]);

      // The confirmation would cover "Zmień profil" at the bottom.
      ScaffoldMessenger.of(
        tester.element(find.byType(AppNavBar)),
      ).removeCurrentSnackBar();
      await tester.ensureVisible(find.text('Zmień profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zmień profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Child'));
      await tester.pumpAndSettle();
      // Back on the profile tab, now as the child.
      expect(find.text('Child Name'), findsOneWidget);
      // The child's details editor, not the trainer's.
      expect(find.text('Dane osobowe'), findsOneWidget);
      expect(find.text('Dziecko'), findsOneWidget);
    },
  );

  testWidgets(
    'validates trimmed required names and length limits before saving',
    (tester) async {
      await openEditor(tester);
      await tester.enterText(field(0), ' \t ');
      await tester.enterText(field(1), 'x' * 81);
      await tester.enterText(field(2), '1' * 21);
      await save(tester);

      expect(find.text('To pole jest wymagane.'), findsOneWidget);
      expect(find.text('Wpisz maksymalnie 80 znaków.'), findsOneWidget);
      expect(find.text('Wpisz maksymalnie 20 znaków.'), findsOneWidget);
      expect(adapter.patches, isEmpty);
    },
  );

  testWidgets('always copies a new name to the own customer profile', (
    tester,
  ) async {
    await openEditor(tester);
    await tester.enterText(field(0), 'Maria');
    await tester.tap(find.byKey(const Key('staffProfileSave')));
    await tester.pumpAndSettle();

    expect(find.text('Zmiana na obu profilach'), findsOneWidget);
    expect(
      find.text('Nowe imię zostanie zapisane również w Twoim profilu klienta.'),
      findsOneWidget,
    );
    expect(find.text('Tylko ten profil'), findsNothing);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Zmienić też drugi profil?'), findsNothing);
    expect(adapter.patches.single['firstName'], 'Maria');
    expect(adapter.otherPatches, {
      '/api/v1/me/customer-profiles/self': {'firstName': 'Maria'},
    });
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppNavBar)),
    );
    final session =
        (container.read(authControllerProvider) as Authenticated).session;
    // Only the first name changed, so the customer profile keeps its last name.
    expect(session.displayName, 'Maria Name');
    expect(session.profiles.first.displayName, 'Maria Name');
  });

  testWidgets('a changed phone is only asked about', (tester) async {
    await openEditor(tester);
    await tester.enterText(field(2), '600700800');
    await tester.tap(find.byKey(const Key('staffProfileSave')));
    await tester.pumpAndSettle();

    expect(find.text('Zmiana na obu profilach'), findsNothing);
    expect(
      find.text(
        'Masz też profil klienta. Zapisać nowy numer telefonu również w nim?',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Oba profile'));
    await tester.pumpAndSettle();

    expect(adapter.otherPatches, {
      '/api/v1/me/customer-profiles/self': {'phone': '600700800'},
    });
  });

  testWidgets('a changed name and phone: notice first, then the question', (
    tester,
  ) async {
    await openEditor(tester);
    await tester.enterText(field(0), 'Maria');
    await tester.enterText(field(1), 'Kowalska');
    await tester.enterText(field(2), '600700800');
    await tester.tap(find.byKey(const Key('staffProfileSave')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Nowe imię i nazwisko zostaną zapisane również w Twoim profilu klienta.',
      ),
      findsOneWidget,
    );
    expect(find.text('Zmienić też drugi profil?'), findsNothing);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Zmienić też drugi profil?'), findsOneWidget);
    await tester.tap(find.text('Tylko ten profil'));
    await tester.pumpAndSettle();

    expect(adapter.patches.single, {
      'firstName': 'Maria',
      'lastName': 'Kowalska',
      'phone': '600700800',
    });
    expect(adapter.otherPatches, {
      '/api/v1/me/customer-profiles/self': {
        'firstName': 'Maria',
        'lastName': 'Kowalska',
      },
    });
  });

  testWidgets('dismissing the name notice cancels the save', (tester) async {
    await openEditor(tester);
    await tester.enterText(field(1), 'Kowalska');
    await tester.tap(find.byKey(const Key('staffProfileSave')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Nowe nazwisko zostanie zapisane również w Twoim profilu klienta.',
      ),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(adapter.patches, isEmpty);
    expect(adapter.otherPatches, isEmpty);
    expect(find.byType(StaffProfileEditScreen), findsOneWidget);
  });

  testWidgets('rejects digits in names and letters in the phone', (
    tester,
  ) async {
    await openEditor(tester);
    await tester.enterText(field(0), 'Anna2');
    await tester.enterText(field(1), '12345');
    await tester.enterText(field(2), 'abcdef');
    await save(tester);

    expect(
      find.text('Używaj tylko liter, spacji, myślników i apostrofów.'),
      findsNWidgets(2),
    );
    expect(
      find.text('Wpisz numer z cyframi, np. +48 600 100 200.'),
      findsOneWidget,
    );
    expect(adapter.patches, isEmpty);
  });

  testWidgets('a failed save keeps typed values and can be retried', (
    tester,
  ) async {
    adapter.saveStatus = 500;
    await openEditor(tester);
    await tester.enterText(field(0), 'Maria');
    await tester.enterText(field(2), '+48 555 123 456');
    await save(tester);

    expect(find.byType(StaffProfileEditScreen), findsOneWidget);
    expect(find.text('Maria'), findsOneWidget);
    expect(find.text('+48 555 123 456'), findsOneWidget);
    expect(
      find.text('Nie udało się zapisać zmian. Spróbuj ponownie.'),
      findsOneWidget,
    );
    expect(find.text('Zmiany zostały zapisane.'), findsNothing);

    adapter.saveStatus = 200;
    await save(tester);
    expect(adapter.patches, hasLength(2));
    expect(find.text('Maria Nowak'), findsOneWidget);
    expect(find.text('Zmiany zostały zapisane.'), findsOneWidget);
  });

  testWidgets('a failed fetch offers retry and then populates the form', (
    tester,
  ) async {
    adapter.fetchStatus = 500;
    await openEditor(tester);
    expect(find.text('Nie udało się pobrać danych osobowych.'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    adapter.fetchStatus = 200;
    await tester.tap(find.text('Spróbuj ponownie'));
    await tester.pumpAndSettle();
    expect(adapter.fetchCount, 2);
    expect(find.text('Anna'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(3));
  });

  testWidgets('shows loading until profile data arrives', (tester) async {
    adapter.pendingFetch = Completer<ResponseBody>();
    await openEditor(tester, settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    adapter.pendingFetch!.complete(adapter.response(200));
    await tester.pumpAndSettle();
    expect(find.text('Anna'), findsOneWidget);
  });

  testWidgets('blocks duplicate saves while the request is pending', (
    tester,
  ) async {
    adapter.pendingSave = Completer<ResponseBody>();
    await openEditor(tester);
    await tester.tap(find.byKey(const Key('staffProfileSave')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<AppButton>(find.byKey(const Key('staffProfileSave')))
          .loading,
      isTrue,
    );
    // A second tap does nothing.
    await tester.tap(find.byKey(const Key('staffProfileSave')));
    await tester.pump();
    expect(adapter.patches, hasLength(1));

    adapter.pendingSave!.complete(adapter.response(200));
    await tester.pumpAndSettle();
    expect(find.text('Zmiany zostały zapisane.'), findsOneWidget);
  });

  testWidgets(
    'a save completed after Back does not pop the profile or show success',
    (tester) async {
      adapter.pendingSave = Completer<ResponseBody>();
      await openEditor(tester);
      await tester.tap(find.byKey(const Key('staffProfileSave')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      expect(adapter.patches, hasLength(1));

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pump();
      adapter.pendingSave!.complete(adapter.response(200));
      await tester.pumpAndSettle();

      expect(find.byType(StaffProfileEditScreen), findsNothing);
      expect(find.text('Dane osobowe'), findsOneWidget);
      expect(find.text('Anna Nowak'), findsOneWidget);
      expect(find.text('Zmiany zostały zapisane.'), findsNothing);
    },
  );

  testWidgets('the form scrolls with a keyboard and large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openEditor(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.showKeyboard(field(2));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('staffProfileSave')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('staffProfileSave')).hitTestable(),
      findsOneWidget,
    );
  });
}
