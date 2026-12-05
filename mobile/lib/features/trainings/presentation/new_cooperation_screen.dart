import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_pass_line.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// What a child's row says about them: "Dziecko · ur. 2017 · rodzic: Anna
/// Nowak", or "opiekun: …" for a guardian who is not a parent.
String childDescription(AppLocalizations l10n, CustomerSummary customer) {
  final guardian = customer.guardians.firstOrNull;
  return [
    l10n.traineesChild,
    if (customer.birthDate case final born?)
      l10n.newCooperationBirthYear('${born.year}'),
    if (guardian != null)
      guardian.relation == 'PARENT'
          ? l10n.newCooperationParent(guardian.name)
          : l10n.newCooperationGuardian(guardian.name),
  ].join(' · ');
}

/// "Nowa współpraca" (#281): finds a client of the studio, one is chosen and
/// "Rozpocznij współpracę" makes them the trainer's trainee.
class NewCooperationScreen extends ConsumerStatefulWidget {
  const NewCooperationScreen({super.key});

  /// How long typing must pause before the search is sent.
  static const searchDelay = Duration(milliseconds: 300);

  @override
  ConsumerState<NewCooperationScreen> createState() =>
      _NewCooperationScreenState();
}

class _NewCooperationScreenState extends ConsumerState<NewCooperationScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';
  CustomerSummary? _selected;
  bool _saving = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(NewCooperationScreen.searchDelay, () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  Future<void> _register() async {
    final customer = _selected;
    if (customer == null || _saving) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(traineesApiProvider).assign(customer.id);
      if (!mounted) return;
      ref.invalidate(ownTraineesProvider);
      ref.invalidate(traineeOverviewsProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.newCooperationRegistered(customer.displayName)),
        ),
      );
      context.pop();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(traineesErrorMessage(e, l10n))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final auth = ref.watch(authControllerProvider);
    final session = switch (auth) {
      Authenticated(:final session) => session,
      _ => null,
    };
    final assignedIds = session == null
        ? const <String>{}
        : {
            for (final trainee
                in ref.watch(ownTraineesProvider(session.accountId)).value ??
                    const <Trainee>[])
              trainee.customerId,
          };
    final scope = trainerOverviewScope(auth);
    final overviews = scope == null
        ? const <String, TraineeOverview>{}
        : {
            for (final item
                in ref.watch(traineeOverviewsProvider(scope)).value?.items ??
                    const <TraineeOverview>[])
              item.customerId: item,
          };
    final provider = customerSearchProvider(_query);

    return EarlierLayouts.off(
      child: ClientFormTheme(
        child: Scaffold(
          backgroundColor: ct.colors.background,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SubPageHeader(
                backLabel: l10n.navTrainees,
                title: l10n.newCooperationTitle,
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(sp.page, sp.s, sp.page, 0),
                child: TextField(
                  key: const Key('newCooperationSearch'),
                  controller: _searchController,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l10n.newCooperationSearchHint,
                    prefixIcon: Icon(
                      Icons.search,
                      size: ct.sizes.icon,
                      color: ct.colors.muted,
                    ),
                  ),
                  onChanged: _onQueryChanged,
                ),
              ),
              Expanded(
                child: ref
                    .watch(provider)
                    .when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, _) => ClientErrorState(
                        text: traineesErrorMessage(error, l10n, loading: true),
                        retryLabel: l10n.traineesRetry,
                        onRetry: () => ref.invalidate(provider),
                      ),
                      data: (customers) => ListView(
                        padding: EdgeInsets.only(bottom: sp.l),
                        children: [
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              sp.page,
                              sp.l,
                              sp.page,
                              sp.s,
                            ),
                            child: Text(
                              customers.isEmpty
                                  ? l10n.newCooperationNoResults
                                  : l10n.newCooperationResults(
                                      customers.length,
                                    ),
                              style: ct.text.meta,
                            ),
                          ),
                          for (final (i, customer) in customers.indexed)
                            _CustomerRow(
                              customer,
                              subtitle: _subtitle(
                                l10n,
                                customer,
                                assigned: assignedIds.contains(customer.id),
                                overview: overviews[customer.id],
                              ),
                              selected: _selected?.id == customer.id,
                              last: i == customers.length - 1,
                              onTap:
                                  _saving || assignedIds.contains(customer.id)
                                  ? null
                                  : () => setState(() => _selected = customer),
                            ),
                          if (canCreateClientAccounts(auth))
                            _NewAccountLink(
                              onTap: _saving
                                  ? null
                                  : () => context.pushReplacement(
                                      newClientAccountLocation,
                                    ),
                            ),
                        ],
                      ),
                    ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    sp.page,
                    sp.m,
                    sp.page,
                    sp.section,
                  ),
                  child: AppButton.primary(
                    key: const Key('newCooperationStart'),
                    label: l10n.newCooperationConfirm,
                    loading: _saving,
                    onPressed: _selected == null ? null : _register,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A child's age and guardian; for an adult, their pass when they already
  /// train with the trainer, or their date of birth.
  static String _subtitle(
    AppLocalizations l10n,
    CustomerSummary customer, {
    required bool assigned,
    required TraineeOverview? overview,
  }) {
    final about = customer.isChild
        ? childDescription(l10n, customer)
        : overview != null
        ? traineePassLine(l10n, traineePersonalPass(overview))
        : customer.birthDate != null
        ? l10n.traineesBirthDate(formatBirthDate(customer.birthDate!))
        : l10n.traineesAdult;
    return [
      about,
      if (assigned) l10n.newCooperationAlreadyAssigned,
    ].join(' · ');
  }
}

/// A client found by the search, with a radio on the right.
class _CustomerRow extends StatelessWidget {
  const _CustomerRow(
    this.customer, {
    required this.subtitle,
    required this.selected,
    required this.last,
    required this.onTap,
  });

  final CustomerSummary customer;
  final String subtitle;
  final bool selected;
  final bool last;

  /// `null` when the customer cannot be chosen.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final enabled = onTap != null;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      child: InkWell(
        key: Key('customer-${customer.id}'),
        onTap: onTap,
        child: Container(
          color: selected ? c.primarySoft : null,
          padding: EdgeInsets.symmetric(horizontal: sp.page, vertical: sp.m),
          foregroundDecoration: BoxDecoration(
            border: Border(
              top: ct.hairline,
              bottom: last ? ct.hairline : BorderSide.none,
            ),
          ),
          child: Row(
            children: [
              SquareAvatar(
                initials: SquareAvatar.initialsOf(customer.displayName),
                background: enabled ? c.primary : c.faint,
                foreground: c.onPrimary,
                size: ct.sizes.avatarSmall,
              ),
              SizedBox(width: sp.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.displayName,
                      style: enabled
                          ? ct.text.rowTitle
                          : ct.text.rowTitle.copyWith(color: c.muted),
                    ),
                    Text(subtitle, style: ct.text.meta),
                  ],
                ),
              ),
              SizedBox(width: sp.m),
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: enabled ? c.ink : c.faint,
                size: ct.sizes.icon,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Nie ma tej osoby w studiu? Załóż konto klientowi".
class _NewAccountLink extends StatelessWidget {
  const _NewAccountLink({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    return InkWell(
      key: const Key('newCooperationCreateAccount'),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sp.page, vertical: sp.l),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${l10n.newCooperationNotListed} '),
              TextSpan(
                text: l10n.traineesNewClientAccount,
                style: ct.text.meta.copyWith(
                  color: ct.colors.ink,
                  decoration: TextDecoration.underline,
                  decorationColor: ct.colors.ink,
                ),
              ),
            ],
          ),
          style: ct.text.meta,
        ),
      ),
    );
  }
}
