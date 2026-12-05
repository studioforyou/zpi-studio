import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/communication/presentation/chat_format.dart';
import 'package:mobile/features/communication/presentation/messages_screen.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_pass_line.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Opens the search of participants to start working with.
const newCooperationLocation = trainerNewCooperationPath;

/// Opens the form that creates a client account for a new trainee.
const newClientAccountLocation = trainerNewClientAccountPath;

/// Whether the signed-in trainer may create client accounts.
bool canCreateClientAccounts(AuthState auth) => switch (auth) {
  Authenticated(:final session) => session.can(Session.customerAccountCreate),
  _ => false,
};

/// "+" on the Podopieczni tab (#281): finding a client of the studio or,
/// with the permission, creating an account for a new one.
Future<void> showAddTraineeSheet(
  BuildContext context, {
  required bool canCreateAccounts,
}) async {
  final l10n = AppLocalizations.of(context);
  final location = await showAppSheet<String>(
    context,
    builder: (context) {
      final ct = context.ct;
      Widget row(
        IconData icon,
        String title,
        String hint,
        String to, {
        bool last = false,
      }) => AppRow(
        key: Key('addTrainee-$to'),
        leading: Icon(icon, color: ct.colors.ink, size: ct.sizes.icon),
        title: title,
        subtitle: hint,
        horizontalPadding: 0,
        bottomLine: last,
        onTap: () => Navigator.of(context).pop(to),
      );
      return EarlierLayouts.off(
        child: AppSheet(
          title: l10n.traineesAddTitle,
          titleSmall: true,
          children: [
            SizedBox(height: ct.spacing.section),
            row(
              Icons.search,
              l10n.traineesAddFind,
              l10n.traineesAddFindHint,
              newCooperationLocation,
              last: !canCreateAccounts,
            ),
            if (canCreateAccounts)
              row(
                Icons.mark_email_unread_outlined,
                l10n.traineesNewClientAccount,
                l10n.traineesAddCreateHint,
                newClientAccountLocation,
                last: true,
              ),
          ],
        ),
      );
    },
  );
  if (location != null && context.mounted) await context.push(location);
}

/// Participants the signed-in trainer works with (#281): a search, their
/// count and one row each with the pass and the next training.
class TraineesTab extends ConsumerStatefulWidget {
  const TraineesTab({super.key});

  @override
  ConsumerState<TraineesTab> createState() => _TraineesTabState();
}

class _TraineesTabState extends ConsumerState<TraineesTab>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final scope = trainerOverviewScope(ref.read(authControllerProvider));
    if (scope == null) return;
    ref.invalidate(traineeOverviewsProvider(scope));
    try {
      final request = ref.refresh(ownTraineesProvider(scope.accountId).future);
      await request;
    } catch (_) {
      // The list shows its error and retry action.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final scope = trainerOverviewScope(ref.watch(authControllerProvider));
    if (scope == null) return const SizedBox();
    final provider = ownTraineesProvider(scope.accountId);

    return EarlierLayouts.off(
      child: ref
          .watch(provider)
          .when(
            skipLoadingOnRefresh: false,
            skipLoadingOnReload: false,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => ClientErrorState(
              text: traineesErrorMessage(error, l10n, loading: true),
              retryLabel: l10n.traineesRetry,
              onRetry: () => ref.invalidate(provider),
            ),
            data: (trainees) {
              final summaries = trainees.isEmpty
                  ? null
                  : ref.watch(traineeOverviewsProvider(scope));
              final summaryData = summaries?.asData?.value;
              final byCustomer = {
                for (final item in summaryData?.items ?? <TraineeOverview>[])
                  item.customerId: item,
              };
              final checkedOn = summaryData?.checkedOn;
              final recent = checkedOn == null
                  ? null
                  : ref
                        .watch(
                          ownPersonalTrainingsProvider((
                            scope: scope,
                            window: traineeAttentionWindow(checkedOn),
                          )),
                        )
                        .value;
              final query = _query.toLowerCase();
              final shown = [
                for (final trainee in trainees)
                  if (trainee.displayName.toLowerCase().contains(query))
                    trainee,
              ];
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  padding: EdgeInsets.only(bottom: sp.l),
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(sp.page, sp.s, sp.page, 0),
                      child: ClientFormTheme(
                        child: TextField(
                          key: const Key('traineesSearch'),
                          controller: _search,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: l10n.traineesSearch,
                            prefixIcon: Icon(
                              Icons.search,
                              size: ct.sizes.icon,
                              color: ct.colors.muted,
                            ),
                          ),
                          onChanged: (value) =>
                              setState(() => _query = value.trim()),
                        ),
                      ),
                    ),
                    if (summaries?.hasError ?? false)
                      InfoStrip(
                        key: const Key('traineesSummaryError'),
                        text: l10n.traineeOverviewSummaryError,
                        actionLabel: l10n.traineesRetry,
                        onAction: () =>
                            ref.invalidate(traineeOverviewsProvider(scope)),
                      ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        sp.page,
                        sp.l,
                        sp.page,
                        sp.s,
                      ),
                      child: Text(
                        trainees.isEmpty
                            ? l10n.traineesEmpty
                            : shown.isEmpty
                            ? l10n.traineesNoMatch
                            : l10n.traineesCount(shown.length),
                        key: const Key('traineesCount'),
                        style: ct.text.meta,
                      ),
                    ),
                    for (final (i, trainee) in shown.indexed)
                      _TraineeRow(
                        trainee,
                        overview: byCustomer[trainee.customerId],
                        toClear: switch (byCustomer[trainee.customerId]) {
                          final overview? => traineeAttentionCount(
                            recent?.items.where(
                                  (training) =>
                                      training.customerId == trainee.customerId,
                                ) ??
                                const [],
                            overview.attentionTraining,
                          ),
                          null => 0,
                        },
                        last: i == shown.length - 1,
                        onOpen: trainee.isActive
                            ? () => context.push(
                                trainerTraineeLocation(trainee.customerId),
                              )
                            : null,
                      ),
                  ],
                ),
              );
            },
          ),
    );
  }
}

/// Opens the conversation with a trainee, creating it if needed.
Future<void> writeToTrainee(
  BuildContext context,
  WidgetRef ref,
  String customerId,
) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final conversation = await ref
        .read(conversationsApiProvider)
        .startWithTrainee(customerId);
    if (context.mounted) {
      await context.push(
        conversationLocation(AppRole.trainer, conversation.id),
      );
    }
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          e is ApiException && e.statusCode == 422
              ? l10n.messagesNoAccount
              : messagesErrorMessage(e, l10n),
        ),
      ),
    );
  }
}

/// Asks and ends the cooperation with a trainee (#281); `true` once ended.
Future<bool> endCooperation(
  BuildContext context,
  WidgetRef ref, {
  required String customerId,
  required String name,
}) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showAppSheet<bool>(
    context,
    builder: (context) => AppSheet(
      title: l10n.traineesEndTitle,
      titleSmall: true,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton.primary(
            key: const Key('confirmEndCooperation'),
            label: l10n.traineesEndConfirm,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          AppButton.ghost(
            label: l10n.traineesCancel,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
      children: [SheetWarning(l10n.traineesEndText(name))],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  var ended = false;
  try {
    await ref.read(traineesApiProvider).unassign(customerId);
    ended = true;
    messenger.showSnackBar(SnackBar(content: Text(l10n.traineesEnded(name))));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(traineesErrorMessage(e, l10n))),
    );
  }
  ref.invalidate(ownTraineesProvider);
  ref.invalidate(traineeOverviewsProvider);
  return ended;
}

/// The days of personal trainings whose problems the list counts: the last
/// 92 days and today, as long as the server reads at once.
ScheduleWindow traineeAttentionWindow(DateTime today) => (
  from: DateTime(today.year, today.month, today.day - 92),
  to: DateTime(today.year, today.month, today.day + 1),
);

/// How many of [trainings] need to be cleared up; at least one when the
/// server names such a training outside them.
int traineeAttentionCount(
  Iterable<TraineeTraining> trainings,
  TraineeTraining? attention,
) {
  final count = trainings
      .where((training) => training.requiresAttention)
      .length;
  return count == 0 && attention != null ? 1 : count;
}

/// One trainee: initials, name, the pass in one muted line and, only when
/// something needs the trainer, an orange line; a chevron.
class _TraineeRow extends StatelessWidget {
  const _TraineeRow(
    this.trainee, {
    required this.overview,
    required this.toClear,
    required this.last,
    required this.onOpen,
  });

  final Trainee trainee;
  final TraineeOverview? overview;

  /// Trainings that need to be cleared up.
  final int toClear;
  final bool last;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final overview = this.overview;
    final line = !trainee.isActive
        ? l10n.traineesInactive
        : trainee.isAwaitingActivation
        ? l10n.traineesAwaitingActivation
        : overview == null
        ? null
        : traineeListPassLine(l10n, traineeActivePasses(overview).firstOrNull);
    return Semantics(
      button: onOpen != null,
      child: InkWell(
        key: Key('trainee-${trainee.customerId}'),
        onTap: onOpen,
        child: Container(
          padding: EdgeInsets.fromLTRB(sp.page, sp.m, sp.s, sp.m),
          decoration: BoxDecoration(
            border: Border(
              top: ct.hairline,
              bottom: last ? ct.hairline : BorderSide.none,
            ),
          ),
          child: Row(
            children: [
              SquareAvatar(
                initials: SquareAvatar.initialsOf(trainee.displayName),
                background: trainee.isActive ? c.primary : c.faint,
                foreground: c.onPrimary,
                size: ct.sizes.avatarSmall,
              ),
              SizedBox(width: sp.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trainee.displayName,
                      style: trainee.isActive
                          ? ct.text.rowTitle
                          : ct.text.rowTitle.copyWith(color: c.muted),
                    ),
                    if (line != null)
                      Text(
                        line,
                        key: Key('traineePass-${trainee.customerId}'),
                        style: ct.text.meta,
                      ),
                    if (toClear > 0 && trainee.isActive)
                      Text(
                        l10n.traineesToClear(toClear),
                        key: Key('traineeToClear-${trainee.customerId}'),
                        style: ct.text.meta.copyWith(color: c.orangeText),
                      ),
                  ],
                ),
              ),
              if (onOpen != null)
                Icon(Icons.chevron_right, color: c.muted, size: ct.sizes.icon)
              else
                SizedBox(width: ct.sizes.icon),
            ],
          ),
        ),
      ),
    );
  }
}

/// A date of birth as shown next to a participant's name, e.g. `12.05.2015`.
String formatBirthDate(DateTime date) =>
    DateFormat('dd.MM.y', 'pl').format(date);

/// A message for a failed trainees request, by its HTTP status.
String traineesErrorMessage(
  Object error,
  AppLocalizations l10n, {
  bool loading = false,
}) {
  if (error is ApiException) {
    return switch (error.statusCode) {
      null => l10n.traineesNetworkError,
      401 || 403 => l10n.traineesAccessError,
      404 when loading => l10n.traineesNoStaffProfile,
      409 => l10n.traineesAlreadyAssigned,
      422 => l10n.traineesNotAvailable,
      _ => loading ? l10n.traineesLoadError : l10n.traineesSaveError,
    };
  }
  return loading ? l10n.traineesLoadError : l10n.traineesSaveError;
}
