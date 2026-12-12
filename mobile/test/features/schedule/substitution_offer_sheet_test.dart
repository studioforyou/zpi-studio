import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/schedule/presentation/substitution_offer_sheet.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

const _session = Session(
  accountId: 'account',
  displayName: 'Marek',
  roles: [AppRole.trainer],
  activeRole: AppRole.trainer,
  staffProfileId: 'marek',
  profiles: [],
  activeProfileId: null,
);

class _Auth extends AuthController {
  @override
  AuthState build() => const Authenticated(_session);
}

final _startsAt = DateTime(2030, 11, 7, 18);

SubstitutionOffer _offer({
  String status = 'OPEN',
  bool available = true,
  String? note,
  List<String> warnings = const [],
}) => SubstitutionOffer(
  id: 'offer',
  eventId: 'event',
  version: status == 'OPEN' ? 0 : 1,
  status: status,
  kind: 'PERSONAL_TRAINING',
  title: 'Trening personalny',
  rooms: 'Sala 1',
  startsAt: _startsAt,
  endsAt: _startsAt.add(const Duration(hours: 1)),
  originalTrainer: 'Ewa Wiśniewska',
  approvalRequired: true,
  canClaim: status == 'OPEN' && available,
  canWithdraw: status == 'CLAIMED',
  unavailableReason: available ? null : 'UNAVAILABLE',
  decisionNote: note,
  warnings: warnings,
);

class _Api extends SubstitutionApi {
  _Api(this.current) : super(Dio());

  SubstitutionOffer current;
  Object? failure;
  final actions = <bool>[];

  @override
  Future<SubstitutionOffer> fetchOffer(String id) async => current;

  @override
  Future<SubstitutionOffer> actOnOffer(
    SubstitutionOffer offer, {
    required bool withdraw,
  }) async {
    actions.add(withdraw);
    if (failure case final error?) throw error;
    current = _offer(status: withdraw ? 'CANCELLED' : 'CLAIMED');
    return current;
  }
}

void main() {
  Future<_Api> pump(WidgetTester tester, SubstitutionOffer offer) async {
    tester.view.physicalSize = const Size(430, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _Api(offer);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          substitutionApiProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          theme: buildClientTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('pl'),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showSubstitutionOfferSheet(
                  context,
                  scope: (accountId: 'account', staffId: 'marek'),
                  id: 'offer',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('shows who asks, when, where and what', (tester) async {
    await pump(tester, _offer(warnings: const ['OUTSIDE_AVAILABILITY']));

    expect(find.text('Zastępstwo do przejęcia'), findsOneWidget);
    expect(find.text('Trening personalny'), findsNWidgets(2));
    expect(find.text('Prosi Ewa Wiśniewska'), findsOneWidget);
    expect(find.text('czwartek 7 listopada'), findsOneWidget);
    expect(find.text('18:00–19:00'), findsOneWidget);
    expect(find.text('Sala 1'), findsOneWidget);
    expect(
      find.textContaining('Termin wypada poza godzinami dostępności'),
      findsOneWidget,
    );
    expect(
      find.text('Przejęcie wymaga zatwierdzenia przez studio.'),
      findsOneWidget,
    );
  });

  testWidgets('claiming asks first, then waits for the studio', (tester) async {
    final api = await pump(tester, _offer());

    await tester.tap(find.byKey(const Key('claimSubstitution')));
    await tester.pumpAndSettle();
    expect(find.text('Przejąć trening?'), findsOneWidget);
    await tester.tap(find.text('Wróć'));
    await tester.pumpAndSettle();
    expect(api.actions, isEmpty);

    await tester.tap(find.byKey(const Key('claimSubstitution')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmClaim')));
    await tester.pumpAndSettle();

    expect(api.actions, [false]);
    expect(find.byKey(const Key('substitutionClaimedStrip')), findsOneWidget);
    expect(
      find.text('Zgłosiłeś przejęcie · czeka na decyzję studia'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('claimSubstitution')), findsNothing);
  });

  testWidgets('a claim waiting for the studio can be withdrawn', (
    tester,
  ) async {
    final api = await pump(tester, _offer(status: 'CLAIMED'));
    expect(
      find.text('Zgłosiłeś przejęcie · czeka na decyzję studia'),
      findsOneWidget,
    );

    await tester.tap(find.text('Wycofaj'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zostaw zgłoszenie'));
    await tester.pumpAndSettle();
    expect(api.actions, isEmpty);

    await tester.tap(find.text('Wycofaj'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmWithdrawClaim')));
    await tester.pumpAndSettle();

    expect(api.actions, [true]);
    expect(find.byKey(const Key('substitutionClaimedStrip')), findsNothing);
    expect(find.text('Wycofane lub odwołane'), findsOneWidget);
  });

  testWidgets('a rejected claim says so with the studio note', (tester) async {
    await pump(tester, _offer(status: 'REJECTED', note: 'Termin zajęty.'));

    expect(find.text('Niezaakceptowane'), findsOneWidget);
    expect(find.text('Termin zajęty.'), findsOneWidget);
    expect(find.byKey(const Key('claimSubstitution')), findsNothing);
    expect(find.byKey(const Key('substitutionClaimedStrip')), findsNothing);
  });

  testWidgets('an offer the trainer cannot take says why', (tester) async {
    await pump(tester, _offer(available: false));

    expect(find.text('Kolizja z grafikiem lub urlopem'), findsOneWidget);
    expect(find.byKey(const Key('claimSubstitution')), findsNothing);
  });

  testWidgets('a conflict does not show a successful claim', (tester) async {
    final api = await pump(tester, _offer());
    api.failure = const SubstitutionException(
      code: 'SUBSTITUTION_NOT_ELIGIBLE',
      message: 'conflict',
    );

    await tester.tap(find.byKey(const Key('claimSubstitution')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmClaim')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Ten termin nie jest już dla Ciebie dostępny. Sprawdź grafik lub '
        'urlopy.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('substitutionClaimedStrip')), findsNothing);
  });

  testWidgets('coming back to the app shows the studio decision', (
    tester,
  ) async {
    final api = await pump(tester, _offer(status: 'CLAIMED'));
    api.current = _offer(status: 'APPROVED');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Przejęcie zatwierdzone. Ten termin znajdziesz w swoim grafiku.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('substitutionClaimedStrip')), findsNothing);
  });
}
