import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/app/intro/login_intro.dart';
import 'package:mobile/app/ping/ping_screen.dart';
import 'package:mobile/app/shell/client_shell.dart';
import 'package:mobile/app/splash/splash_screen.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/features/accounts/presentation/accept_invitation_screen.dart';
import 'package:mobile/features/accounts/presentation/customer_profile_edit_screen.dart';
import 'package:mobile/features/accounts/presentation/login_screen.dart';
import 'package:mobile/features/accounts/presentation/profile_screen.dart';
import 'package:mobile/features/accounts/presentation/reset_password_screen.dart';
import 'package:mobile/features/accounts/presentation/role_picker_screen.dart';
import 'package:mobile/features/accounts/presentation/staff_profile_edit_screen.dart';
import 'package:mobile/features/communication/presentation/chat_pickers.dart';
import 'package:mobile/features/communication/presentation/conversation_screen.dart';
import 'package:mobile/features/communication/presentation/messages_screen.dart';
import 'package:mobile/features/communication/presentation/new_group_chat_screen.dart';
import 'package:mobile/features/communication/presentation/notifications_screen.dart';
import 'package:mobile/features/documents/presentation/document_screen.dart';
import 'package:mobile/features/documents/presentation/documents_screen.dart';
import 'package:mobile/features/passes/presentation/pass_renewal_screen.dart';
import 'package:mobile/features/passes/presentation/passes_screen.dart';
import 'package:mobile/features/schedule/data/series_changes.dart';
import 'package:mobile/features/schedule/presentation/add_class_screen.dart';
import 'package:mobile/features/schedule/presentation/add_consultation_screen.dart';
import 'package:mobile/features/schedule/presentation/add_personal_training_screen.dart';
import 'package:mobile/features/communication/presentation/notification_settings_screen.dart';
import 'package:mobile/features/schedule/presentation/availability_screen.dart';
import 'package:mobile/features/schedule/presentation/time_off_list_screen.dart';
import 'package:mobile/features/schedule/presentation/client/client_classes_screen.dart';
import 'package:mobile/features/schedule/presentation/trainer_schedule_screen.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/presentation/new_cooperation_screen.dart';
import 'package:mobile/features/trainings/presentation/new_client_account_screen.dart';
import 'package:mobile/features/trainings/presentation/group_class_details_screen.dart';
import 'package:mobile/features/trainings/presentation/widgets/group_class_widgets.dart';
import 'package:mobile/features/trainings/presentation/trainee_overview_screen.dart';
import 'package:mobile/features/trainings/presentation/training_history_screen.dart';
import 'package:mobile/features/trainings/presentation/trainees_screen.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/app_sheet.dart';

const splashPath = '/splash';
const loginPath = '/login';
const pingPath = '/ping';
const rolePickerPath = '/choose-role';
const resetPasswordPath = '/reset-password';

/// Opened from the invitation e-mail link, with the `token` query parameter.
const invitePath = '/invite';

/// The Zajęcia tab: the calendar of classes. The app opens on it.
const clientSchedulePath = '/client/schedule';
const clientPassesPath = '/client/passes';
const clientPassRenewalSubPath = 'renew/:passId';

/// The renewal of one pass, opened from a reminder that it runs out.
String clientPassRenewalLocation(String passId) =>
    '$clientPassesPath/renew/${Uri.encodeComponent(passId)}';

/// The person's own classes: the Zajęcia tab, which opens on them.
const clientReservationsPath = clientSchedulePath;
const clientClassDetailsSubPath = 'classes/:eventId';

/// The class sheet of [eventId], for [profileId] when it is not the active
/// profile (a family member), with the account's [booked] profiles; opened
/// [fromChanges] it leads back to the list of changes.
String clientClassDetailsLocation(
  String eventId, {
  String? profileId,
  List<String>? booked,
  bool fromChanges = false,
}) {
  final query = {
    'profile': ?profileId,
    if (fromChanges) 'from': 'changes',
    if (booked != null && booked.isNotEmpty) 'booked': booked.join(','),
  };
  return Uri(
    path: '$clientSchedulePath/classes/${Uri.encodeComponent(eventId)}',
    queryParameters: query.isEmpty ? null : query,
  ).toString();
}

const clientMessagesPath = '/client/messages';
const notificationsSubPath = 'notifications';

/// Opened with the bell in the header of every client tab; it covers the
/// navigation bar.
const clientNotificationsPath = '/client/notifications';
const clientTrainerPickerSubPath = 'to-trainer';
const clientProfilePath = '/client/profile';
const clientProfileEditSubPath = 'edit';
const clientDocumentsSubPath = 'documents';
const profileNotificationsSubPath = 'notifications';
const clientNotificationSettingsPath =
    '$clientProfilePath/$profileNotificationsSubPath';
const clientTrainingHistorySubPath = 'history';
const clientTrainingHistoryPath =
    '$clientSchedulePath/$clientTrainingHistorySubPath';

const trainerSchedulePath = '/trainer/schedule';

/// The Grafik on [day] (today when `null`), with the substitution offer
/// [offerId] or the event [eventId] opened over it (#281).
String trainerScheduleLocation({
  DateTime? day,
  String? offerId,
  String? eventId,
}) {
  final query = {
    if (day != null)
      'day':
          '${day.year.toString().padLeft(4, '0')}-'
          '${day.month.toString().padLeft(2, '0')}-'
          '${day.day.toString().padLeft(2, '0')}',
    if (offerId != null && offerId.isNotEmpty) 'offer': offerId,
    if (eventId != null && eventId.isNotEmpty) 'event': eventId,
  };
  return Uri(
    path: trainerSchedulePath,
    queryParameters: query.isEmpty ? null : query,
  ).toString();
}

/// The local day of a date or a time in a link or a notification, or `null`.
DateTime? linkDay(String? value) {
  final parsed = value == null ? null : DateTime.tryParse(value);
  if (parsed == null) return null;
  final local = parsed.isUtc ? parsed.toLocal() : parsed;
  return DateTime(local.year, local.month, local.day);
}

/// The Podopieczni tab: the trainees the trainer works with.
const trainerTraineesPath = '/trainer/trainees';

/// The earlier list of substitutions; its links open the Grafik (#281).
const trainerSubstitutionsPath = '$trainerTraineesPath/substitutions';
const trainerNewCooperationPath =
    '$trainerTraineesPath/$trainerNewCooperationSubPath';
const trainerNewClientAccountPath =
    '$trainerTraineesPath/$trainerNewClientAccountSubPath';

/// The overview of one trainee.
String trainerTraineeLocation(String customerId) =>
    '$trainerTraineesPath/${Uri.encodeComponent(customerId)}';

/// A personal training planned from a trainee's overview.
const trainerTraineePlanSubPath = 'plan';
String trainerTraineePlanLocation(String customerId) =>
    '${trainerTraineeLocation(customerId)}/$trainerTraineePlanSubPath';
const trainerMessagesPath = '/trainer/messages';

/// Opened with the bell in the header of every trainer tab; it covers the
/// navigation bar.
const trainerNotificationsPath = '/trainer/notifications';
const trainerTraineePickerSubPath = 'to-trainee';
const trainerNewGroupChatSubPath = 'new-chat';
const trainerProfilePath = '/trainer/profile';
const trainerAvailabilitySubPath = 'availability';
const trainerTimeOffSubPath = 'time-off';
const trainerAvailabilityPath =
    '$trainerProfilePath/$trainerAvailabilitySubPath';

/// "Moje urlopy", above the availability.
const trainerTimeOffPath = '$trainerAvailabilityPath/$trainerTimeOffSubPath';
const trainerProfileEditSubPath = 'edit';
const trainerNotificationSettingsPath =
    '$trainerProfilePath/$profileNotificationsSubPath';
const trainerNewCooperationSubPath = 'new-cooperation';
const trainerNewClientAccountSubPath = 'new-client';
const trainerAddClassSubPath = 'new-class';
const trainerAddClassPath = '$trainerSchedulePath/$trainerAddClassSubPath';
const trainerAddConsultationPath = '$trainerSchedulePath/new-consultation';
const trainerAddPersonalTrainingPath =
    '$trainerSchedulePath/new-personal-training';

/// The trainer's earlier Treningi tab, kept for older links and push
/// notifications: its locations open the same screens in the Podopieczni tab.
const _legacyTrainingsPath = '/trainer/trainings';

/// The earlier location of the trainer's notifications, under Wiadomości.
const _legacyTrainerNotificationsPath =
    '$trainerMessagesPath/$notificationsSubPath';

/// Where an earlier trainer [uri] now leads, or `null` when it is current.
String? _legacyTrainerLocation(Uri uri) {
  final path = uri.path;
  String? moved;
  if (path == _legacyTrainerNotificationsPath) {
    moved = trainerNotificationsPath;
  } else if (path == _legacyTrainingsPath ||
      path.startsWith('$_legacyTrainingsPath/')) {
    var rest = path.substring(_legacyTrainingsPath.length);
    // A trainee's overview was at `trainings/trainees/:customerId`.
    if (rest.startsWith('/trainees/')) {
      rest = rest.substring('/trainees'.length);
    }
    moved = '$trainerTraineesPath$rest';
  }
  // The substitutions screen is gone: its offer opens over the Grafik.
  if ((moved ?? path) == trainerSubstitutionsPath) {
    return trainerScheduleLocation(
      day: linkDay(uri.queryParameters['date']),
      offerId: uri.queryParameters['request'],
    );
  }
  if (moved == null) return null;
  return uri.replace(path: moved).toString();
}

/// The tabs of each role's shell.
const _roleTabs = {
  AppRole.client: [
    clientPassesPath,
    clientSchedulePath,
    clientMessagesPath,
    clientProfilePath,
  ],
  AppRole.trainer: [
    trainerSchedulePath,
    trainerTraineesPath,
    trainerMessagesPath,
    trainerProfilePath,
  ],
};

/// After switching to [role] from [location] in another role's shell: the
/// same tab in the new shell (e.g. the profile tab), or `null` when the new
/// role has no such tab.
String? _sameTab(AppRole role, String location) {
  final segments = Uri.parse(location).pathSegments;
  if (segments.length < 2) {
    return null;
  }
  final path = '/${role.name}/${segments[1]}';
  return _roleTabs[role]!.contains(path) ? path : null;
}

/// One bottom-navigation tab: its route and its navigation bar entry.
typedef _Tab = ({GoRoute route, ShellDestination destination});

_Tab _tab(
  String path,
  Widget screen,
  IconData icon,
  String Function(AppLocalizations) label, {
  List<RouteBase> routes = const [],
  int Function(WidgetRef)? badge,
  Widget Function(GoRouterState state)? builder,
}) => (
  route: GoRoute(
    path: path,
    builder: (_, state) => builder?.call(state) ?? screen,
    routes: routes,
  ),
  destination: ShellDestination(icon: icon, label: label, badge: badge),
);

/// One shell per role, with one branch per tab.
StatefulShellRoute _roleShell(List<_Tab> tabs) {
  final destinations = [for (final tab in tabs) tab.destination];
  final branches = [
    for (final tab in tabs) StatefulShellBranch(routes: [tab.route]),
  ];
  // Only the open tab is built, so a tab the user comes back to starts
  // fresh instead of where it was left (#281).
  return StatefulShellRoute(
    builder: (_, _, navigationShell) => ClientShell(
      navigationShell: navigationShell,
      destinations: destinations,
    ),
    navigatorContainerBuilder: (_, navigationShell, children) =>
        children[navigationShell.currentIndex],
    branches: branches,
  );
}

StatefulShellRoute _clientShell(GlobalKey<NavigatorState> root) => _roleShell([
  _tab(
    clientPassesPath,
    const PassesScreen(),
    Icons.confirmation_number_outlined,
    (l10n) => l10n.navPasses,
    routes: [
      GoRoute(
        path: clientPassRenewalSubPath,
        builder: (_, state) =>
            PassRenewalScreen(passId: state.pathParameters['passId']!),
      ),
    ],
  ),
  _tab(
    clientSchedulePath,
    const ClientClassesScreen(),
    Icons.calendar_today_outlined,
    (l10n) => l10n.navClasses,
    routes: [
      // The class sheet covers the navigation bar, over the calendar.
      GoRoute(
        path: clientClassDetailsSubPath,
        parentNavigatorKey: root,
        pageBuilder: (_, state) => AppSheetPage<GroupClassSheetResult>(
          key: state.pageKey,
          child: Consumer(
            builder: (_, ref, _) {
              final auth = ref.watch(authControllerProvider);
              final active = bookingScope(auth);
              if (active == null) return const SizedBox.shrink();
              // A family member's class keeps the active profile: only
              // the sheet acts for them.
              final profileId = state.uri.queryParameters['profile'];
              final family = clientSession(auth)?.profiles ?? const [];
              final scope =
                  profileId != null && family.any((p) => p.id == profileId)
                  ? (accountId: active.accountId, profileId: profileId)
                  : active;
              return GroupClassDetailsScreen(
                query: (
                  scope: scope,
                  eventId: state.pathParameters['eventId']!,
                ),
                bookedProfileIds: state.uri.queryParameters['booked']?.split(
                  ',',
                ),
                fromChanges: state.uri.queryParameters['from'] == 'changes',
              );
            },
          ),
        ),
      ),
      GoRoute(
        path: clientTrainingHistorySubPath,
        builder: (_, _) => const TrainingHistoryScreen(),
      ),
    ],
    badge: watchOpenScheduleChanges,
  ),
  _tab(
    clientMessagesPath,
    const MessagesScreen(),
    Icons.chat_bubble_outline,
    (l10n) => l10n.navMessages,
    routes: [
      GoRoute(
        path: clientTrainerPickerSubPath,
        builder: (_, _) => const TrainerPickerScreen(),
      ),
    ],
    badge: watchUnreadMessages,
  ),
  _tab(
    clientProfilePath,
    const ProfileScreen(),
    Icons.person_outline,
    (l10n) => l10n.navProfile,
    routes: [
      GoRoute(
        path: clientProfileEditSubPath,
        builder: (_, _) => const CustomerProfileEditScreen(),
      ),
      GoRoute(
        path: profileNotificationsSubPath,
        builder: (_, _) => const NotificationSettingsScreen(),
      ),
      // Opened with context.push(documentsRoute).
      GoRoute(
        path: clientDocumentsSubPath,
        builder: (_, _) => const DocumentsScreen(),
        routes: [
          GoRoute(
            path: ':documentId',
            builder: (_, state) =>
                DocumentScreen(documentId: state.pathParameters['documentId']!),
          ),
        ],
      ),
    ],
  ),
]);

StatefulShellRoute _trainerShell() => _roleShell([
  _tab(
    trainerSchedulePath,
    const TrainerScheduleScreen(),
    Icons.calendar_today_outlined,
    (l10n) => l10n.navSchedule,
    // A notification or a link opens a day, an offer or an event.
    builder: (state) => TrainerScheduleScreen(
      day: linkDay(state.uri.queryParameters['day']),
      offerId: state.uri.queryParameters['offer'],
      eventId: state.uri.queryParameters['event'],
    ),
    routes: [
      GoRoute(
        path: trainerAddClassSubPath,
        builder: (_, _) => const AddClassScreen(),
      ),
      GoRoute(
        path: 'new-consultation',
        builder: (_, _) => const AddConsultationScreen(),
      ),
      GoRoute(
        path: 'new-personal-training',
        builder: (_, _) => const AddPersonalTrainingScreen(),
      ),
    ],
    badge: watchOpenScheduleChanges,
  ),
  _tab(
    trainerTraineesPath,
    const TraineesScreen(),
    Icons.people_outline,
    (l10n) => l10n.navTrainees,
    routes: [
      GoRoute(
        path: trainerNewCooperationSubPath,
        builder: (_, _) => const NewCooperationScreen(),
      ),
      GoRoute(
        path: trainerNewClientAccountSubPath,
        builder: (_, _) => const NewClientAccountScreen(),
      ),
      GoRoute(
        path: ':customerId',
        builder: (_, state) => TraineeOverviewScreen(
          customerId: state.pathParameters['customerId']!,
        ),
        routes: [
          // "Zaplanuj trening" on the trainee's Pakiety tab.
          GoRoute(
            path: trainerTraineePlanSubPath,
            builder: (_, state) => AddPersonalTrainingScreen(
              customer: state.extra is CustomerSummary
                  ? state.extra! as CustomerSummary
                  : null,
            ),
          ),
        ],
      ),
    ],
  ),
  _tab(
    trainerMessagesPath,
    const MessagesScreen(),
    Icons.chat_bubble_outline,
    (l10n) => l10n.navMessages,
    routes: [
      GoRoute(
        path: trainerTraineePickerSubPath,
        builder: (_, _) => const TraineePickerScreen(),
      ),
      GoRoute(
        path: trainerNewGroupChatSubPath,
        builder: (_, _) => const NewGroupChatScreen(),
      ),
    ],
    badge: watchUnreadInbox,
  ),
  _tab(
    trainerProfilePath,
    const ProfileScreen(),
    Icons.person_outline,
    (l10n) => l10n.navProfile,
    routes: [
      GoRoute(
        path: trainerProfileEditSubPath,
        builder: (_, _) => const StaffProfileEditScreen(),
      ),
      GoRoute(
        path: profileNotificationsSubPath,
        builder: (_, _) => const NotificationSettingsScreen(),
      ),
      // Opened with context.push('/trainer/profile/availability').
      GoRoute(
        path: trainerAvailabilitySubPath,
        builder: (_, _) => const AvailabilityScreen(),
        routes: [
          // Pops the day to show in the calendar, if one was tapped.
          GoRoute(
            path: trainerTimeOffSubPath,
            builder: (_, _) => const TimeOffListScreen(),
          ),
        ],
      ),
    ],
  ),
]);

/// Lets the router re-run `redirect` on auth changes without being rebuilt.
class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = _RouterRefreshNotifier();
  ref.listen(authControllerProvider, (_, _) => notifier.refresh());
  ref.listen(loginCoveredProvider, (_, _) => notifier.refresh());

  final root = GlobalKey<NavigatorState>(debugLabel: 'root');
  final router = GoRouter(
    navigatorKey: root,
    initialLocation: splashPath,
    refreshListenable: notifier,
    redirect: (context, state) {
      // Older links keep working after the trainer tabs changed (#281).
      if (_legacyTrainerLocation(state.uri) case final moved?) return moved;
      final location = state.matchedLocation;
      switch (ref.read(authControllerProvider)) {
        case AuthRestoring():
          if (location == splashPath) {
            return null;
          }
          // An invitation link opened the app: come back to it once the
          // session is known.
          return location == invitePath
              ? Uri(
                  path: splashPath,
                  queryParameters: {'from': state.uri.toString()},
                ).toString()
              : splashPath;
        case Unauthenticated():
          final from = state.uri.queryParameters['from'];
          if (location == splashPath &&
              from != null &&
              Uri.parse(from).path == invitePath) {
            return from;
          }
          return location == loginPath ||
                  location == resetPasswordPath ||
                  location == invitePath ||
                  location == pingPath
              ? null
              : loginPath;
        case Authenticated(:final session, :final choosingRole):
          // Just logged in: stay until the intro covers the login screen.
          if (location == loginPath && !ref.read(loginCoveredProvider)) {
            return null;
          }
          if (choosingRole) {
            if (location == rolePickerPath) {
              return null;
            }
            // Remembers where the picker was opened, to come back there.
            return Uri(
              path: rolePickerPath,
              queryParameters: {'from': location},
            ).toString();
          }
          final role = session.activeRole;
          if (location.startsWith('/${role.name}/')) {
            return null;
          }
          // A profile changed from the profile tab keeps the user there.
          final from = location == rolePickerPath
              ? state.uri.queryParameters['from']
              : location;
          return (from == null ? null : _sameTab(role, from)) ??
              '/${role.name}/schedule';
      }
    },
    routes: [
      GoRoute(path: splashPath, builder: (_, _) => const SplashScreen()),
      GoRoute(path: loginPath, builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: resetPasswordPath,
        builder: (_, state) =>
            ResetPasswordScreen(initialEmail: state.extra as String? ?? ''),
      ),
      GoRoute(
        path: invitePath,
        builder: (_, state) => AcceptInvitationScreen(
          token: state.uri.queryParameters['token'] ?? '',
        ),
      ),
      GoRoute(path: pingPath, builder: (_, _) => const PingScreen()),
      GoRoute(
        path: rolePickerPath,
        builder: (_, _) => const RolePickerScreen(),
      ),
      // A conversation covers the navigation bar; it is outside the shells so
      // that any tab can open it.
      for (final role in AppRole.values)
        GoRoute(
          path: '/${role.name}/messages/chat/:conversationId',
          builder: (_, state) => ConversationScreen(
            conversationId: state.pathParameters['conversationId']!,
          ),
        ),
      for (final path in [clientNotificationsPath, trainerNotificationsPath])
        GoRoute(path: path, builder: (_, _) => const NotificationsScreen()),
      _clientShell(root),
      _trainerShell(),
    ],
  );

  ref.onDispose(notifier.dispose);
  ref.onDispose(router.dispose);
  return router;
});
