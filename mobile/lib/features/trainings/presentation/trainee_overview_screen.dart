import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/features/trainings/data/trainee_card_api.dart';
import 'package:mobile/features/trainings/data/trainee_makeups_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainee_profile_api.dart';
import 'package:mobile/features/trainings/data/trainee_profile_history_api.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_card_view.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_packages_view.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_profile_view.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_trainings_view.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// The muted line under a child's name (#281): "Dziecko, rodzic: Anna
/// Nowak" or "Dziecko, opiekun: …", never gendered. An adult has none.
String? traineeSubtitle(AppLocalizations l10n, TraineeProfile profile) {
  if (!profile.isChild) return null;
  final guardian = profile.guardians.firstOrNull;
  if (guardian == null) return l10n.traineesChild;
  return guardian.relation == 'PARENT'
      ? l10n.traineeChildParent(guardian.displayName)
      : l10n.traineeChildGuardian(guardian.displayName);
}

class TraineeOverviewScreen extends ConsumerWidget {
  const TraineeOverviewScreen({
    required this.customerId,
    this.initialTab = 0,
    super.key,
  });
  final String customerId;

  /// 0 Pakiety, 1 Historia, 2 Karta, 3 Profil.
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = trainerOverviewScope(ref.watch(authControllerProvider));
    if (scope == null) return const SizedBox();
    final query = (scope: scope, customerId: customerId);
    return _OverviewScreen(
      key: ValueKey(query),
      query: query,
      initialTab: initialTab,
    );
  }
}

class _OverviewScreen extends ConsumerStatefulWidget {
  const _OverviewScreen({
    super.key,
    required this.query,
    required this.initialTab,
  });
  final TraineeOverviewQuery query;
  final int initialTab;

  @override
  ConsumerState<_OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends ConsumerState<_OverviewScreen>
    with WidgetsBindingObserver {
  late int _tab = widget.initialTab;

  /// The month the Historia tab shows, when another tab sent the trainer to
  /// it.
  DateTime? _historyMonth;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (trainerOverviewScope(ref.read(authControllerProvider)) !=
        widget.query.scope) {
      return;
    }
    ref.invalidate(traineeOverviewsProvider(widget.query.scope));
    ref.invalidate(traineeOverviewProvider(widget.query));
    // Another trainer of the trainee may have changed the shared card.
    ref.invalidate(traineeCardProvider(widget.query));
    ref.invalidate(traineeMakeupsProvider(widget.query));
    ref.invalidate(traineeProfileHistoryProvider(widget.query));
    ref.invalidate(traineeCalendarProvider);
    try {
      await ref.read(traineeOverviewProvider(widget.query).future);
    } catch (_) {
      // The observed request renders the failure and keeps retry available.
    }
  }

  Future<void> _plan(TraineeOverview trainee) async {
    final profile = ref.read(traineeProfileProvider(widget.query)).value;
    await context.push<Object?>(
      trainerTraineePlanLocation(widget.query.customerId),
      extra: CustomerSummary(
        id: trainee.customerId,
        displayName: trainee.displayName,
        isChild: profile?.isChild ?? false,
        birthDate: profile?.birthDate,
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final result = ref.watch(traineeOverviewProvider(widget.query));
    final profile = ref.watch(traineeProfileProvider(widget.query)).value;
    final name =
        result.value?.trainee.displayName ??
        profile?.displayName ??
        l10n.traineeOverviewTitle;
    return EarlierLayouts.off(
      child: Scaffold(
        backgroundColor: ct.colors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: name,
              child: SubPageHeader(
                key: const Key('traineeHeader'),
                backLabel: l10n.navTrainees,
                title: name,
                titleStyle: ct.text.traineeName,
                titleMaxLines: 1,
                subtitle: profile == null
                    ? null
                    : traineeSubtitle(l10n, profile),
              ),
            ),
            SizedBox(height: ct.spacing.m),
            AppTabs(
              labels: [
                l10n.traineeOverviewPackages,
                l10n.traineeOverviewHistory,
                l10n.traineeCardTab,
                l10n.traineeProfileTab,
              ],
              selected: _tab,
              onChanged: (tab) => setState(() {
                _tab = tab;
                _historyMonth = null;
              }),
            ),
            Expanded(
              child: result.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: false,
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => ClientErrorState(
                  text: l10n.traineeOverviewLoadError,
                  retryLabel: l10n.traineesRetry,
                  onRetry: _refresh,
                ),
                data: (details) => switch (_tab) {
                  0 => TraineePackagesView(
                    query: widget.query,
                    details: details,
                    onRefresh: _refresh,
                    onWrite: () =>
                        writeToTrainee(context, ref, widget.query.customerId),
                    onPlan: details.trainee.isActive
                        ? () => _plan(details.trainee)
                        : null,
                    onShowHistory: (month) => setState(() {
                      _tab = 1;
                      _historyMonth = month;
                    }),
                  ),
                  1 => TraineeTrainingsView(
                    key: ValueKey(_historyMonth),
                    query: widget.query,
                    today: _historyMonth ?? details.checkedOn,
                    checkedAt: details.checkedAt,
                    onRefresh: _refresh,
                  ),
                  2 => TraineeCardView(query: widget.query),
                  _ => TraineeProfileView(
                    query: widget.query,
                    onShowCard: () => setState(() => _tab = 2),
                    onEnded: () => Navigator.of(context).maybePop(),
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
