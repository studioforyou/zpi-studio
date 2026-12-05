import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/app/intro/login_intro.dart';
import 'package:mobile/app/push/push_notifications.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/app/theme/client/client_theme.dart';
import 'package:mobile/app/theme/client/theme_mode.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(pushNotificationsProvider);
    final earlierLayouts = !usesClientLayouts(
      ref.watch(authControllerProvider),
    );
    return MaterialApp.router(
      scaffoldMessengerKey: notificationMessengerKey,
      routerConfig: ref.watch(appRouterProvider),
      builder: (_, child) {
        final app = LoginIntro(child: child!);
        return earlierLayouts ? EarlierLayouts(child: app) : app;
      },
      // Every role uses the redesigned theme (#281), light or dark.
      theme: _light,
      darkTheme: _dark,
      themeMode: ref.watch(themeModeProvider),
      // No cross-fade between light and dark.
      themeAnimationDuration: Duration.zero,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('pl'),
      debugShowCheckedModeBanner: false,
    );
  }
}

final _light = buildClientTheme(Brightness.light);
final _dark = buildClientTheme(Brightness.dark);

/// Whether the screens for [auth] use the client layouts of shared widgets:
/// everything except a signed-in trainer, whose screens are redesigned one by
/// one (#281). Sign-in and the role picker look like the client app.
bool usesClientLayouts(AuthState auth) => switch (auth) {
  Authenticated(:final session, :final choosingRole) =>
    choosingRole || session.activeRole != AppRole.trainer,
  _ => true,
};
