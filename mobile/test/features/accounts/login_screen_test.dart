import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app/app.dart';
import 'package:mobile/app/config/app_config.dart';
import 'package:mobile/core/auth/auth_failure.dart';
import 'package:mobile/core/auth/auth_repository.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

class _FailingAuthRepository implements AuthRepository {
  const _FailingAuthRepository(this.reason);

  final AuthFailureReason reason;

  @override
  Future<Session> login({
    required String email,
    required String password,
  }) async => throw AuthFailure(reason);

  @override
  Future<Session?> restore() async => null;

  @override
  Future<void> logout() async {}

  @override
  Future<void> sendPasswordReset(String email) async {}
}

void main() {
  Future<void> pumpApp(WidgetTester tester, AuthRepository repository) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          unreadMessagesProvider.overrideWith(
            (ref, accountId) => Stream.value(0),
          ),
          authRepositoryProvider.overrideWithValue(repository),
          appConfigProvider.overrideWithValue(
            const AppConfig(
              flavor: AppFlavor.dev,
              apiBaseUrl: 'http://localhost',
            ),
          ),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a failed login stays on the login screen with a message', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const _FailingAuthRepository(AuthFailureReason.invalidCredentials),
    );

    await tester.tap(find.widgetWithText(AppButton, 'Zaloguj się'));
    await tester.pumpAndSettle();

    expect(find.text('Nieprawidłowy e-mail lub hasło.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('a message shows above the button', (tester) async {
    await pumpApp(
      tester,
      const _FailingAuthRepository(AuthFailureReason.accountNotFound),
    );
    final button = find.widgetWithText(AppButton, 'Zaloguj się');

    await tester.tap(button);
    await tester.pumpAndSettle();

    final message = find.text(
      'To konto nie jest zarejestrowane w studiu. '
      'Skontaktuj się z obsługą studia.',
    );
    expect(message, findsOneWidget);
    expect(
      tester.getBottomLeft(message).dy,
      lessThan(tester.getTopLeft(button).dy),
    );
  });

  testWidgets('an account waiting for approval is told so', (tester) async {
    await pumpApp(
      tester,
      const _FailingAuthRepository(AuthFailureReason.pendingApproval),
    );

    await tester.tap(find.widgetWithText(AppButton, 'Zaloguj się'));
    await tester.pumpAndSettle();

    expect(
      find.text('Twoje konto czeka na zatwierdzenie przez studio.'),
      findsOneWidget,
    );
  });
  testWidgets('the login screen also works in the dark system theme', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpApp(
      tester,
      const _FailingAuthRepository(AuthFailureReason.invalidCredentials),
    );

    await tester.tap(find.widgetWithText(AppButton, 'Zaloguj się'));
    await tester.pumpAndSettle();

    expect(find.text('Nieprawidłowy e-mail lub hasło.'), findsOneWidget);
  });

  testWidgets('the password can be shown and hidden', (tester) async {
    await pumpApp(
      tester,
      const _FailingAuthRepository(AuthFailureReason.invalidCredentials),
    );
    TextField password() =>
        tester.widget<TextField>(find.byType(TextField).at(1));
    expect(password().obscureText, isTrue);
    await tester.tap(find.byTooltip('Pokaż hasło'));
    await tester.pump();
    expect(password().obscureText, isFalse);
  });
}
