import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/schedule/data/substitution_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/widgets/group_class_widgets.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Opens the substitution offer [id] of another trainer over the schedule
/// (#281).
Future<void> showSubstitutionOfferSheet(
  BuildContext context, {
  required TrainerOverviewScope scope,
  required String id,
}) => showAppSheet<void>(
  context,
  builder: (_) => EarlierLayouts.off(
    child: SubstitutionOfferSheet(scope: scope, id: id),
  ),
);

String offerTime(SubstitutionOffer offer) =>
    '${DateFormat('HH:mm').format(offer.startsAt)}–'
    '${DateFormat('HH:mm').format(offer.endsAt)}';

/// Why the trainer cannot take an open offer.
String unavailableLabel(AppLocalizations l, String? reason) => switch (reason) {
  'NOT_QUALIFIED' => l.substitutionNotQualified,
  'UNAVAILABLE' => l.substitutionBusy,
  'OWN_EVENT' => l.substitutionOwnEvent,
  'INACTIVE' => l.substitutionInactive,
  _ => l.substitutionOfferUnavailable,
};

/// "Zastępstwo do przejęcia": who asks, when and where, and taking it over,
/// or the trainer's claim waiting for the studio, or how the offer ended.
class SubstitutionOfferSheet extends ConsumerStatefulWidget {
  const SubstitutionOfferSheet({
    super.key,
    required this.scope,
    required this.id,
  });

  final TrainerOverviewScope scope;
  final String id;

  @override
  ConsumerState<SubstitutionOfferSheet> createState() =>
      _SubstitutionOfferSheetState();
}

class _SubstitutionOfferSheetState extends ConsumerState<SubstitutionOfferSheet>
    with WidgetsBindingObserver {
  bool _saving = false;
  String? _error;

  OfferDetailsQuery get _query => (scope: widget.scope, id: widget.id);

  bool get _current =>
      mounted &&
      trainerOverviewScope(ref.read(authControllerProvider)) == widget.scope;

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

  /// A studio decision can arrive while the trainer is reading the offer.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _current) {
      ref.invalidate(substitutionOfferProvider(_query));
    }
  }

  Future<void> _act(SubstitutionOffer offer, {required bool withdraw}) async {
    final l = AppLocalizations.of(context);
    final confirmed = await showAppSheet<bool>(
      context,
      builder: (context) => AppSheet(
        title: withdraw
            ? l.substitutionCancelTitle
            : l.substitutionOfferClaimTitle,
        titleSmall: true,
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppButton.primary(
              key: Key(withdraw ? 'confirmWithdrawClaim' : 'confirmClaim'),
              label: withdraw
                  ? l.substitutionWithdraw
                  : l.substitutionConfirmClaim,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            AppButton.ghost(
              label: withdraw ? l.substitutionKeep : l.classesDismiss,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
        children: [
          SheetWarning(
            withdraw
                ? l.substitutionWithdrawHint
                : offer.approvalRequired
                ? l.substitutionApprovalHint
                : l.substitutionAutomaticHint,
          ),
        ],
      ),
    );
    if (confirmed != true || !_current || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(substitutionApiProvider)
          .actOnOffer(offer, withdraw: withdraw);
      if (!_current) return;
      ref.invalidate(substitutionOfferProvider(_query));
      ref.invalidate(substitutionOffersProvider);
      ref.invalidate(ownSubstitutionsProvider);
      ref.invalidate(ownPersonalTrainingsProvider);
      ref.invalidate(trainerScheduleEventsProvider);
      ref.invalidate(ownScheduleProvider);
    } catch (e) {
      if (!_current) return;
      setState(
        () => _error = switch (e) {
          SubstitutionException(
            code: 'VERSION_CONFLICT' || 'SUBSTITUTION_ALREADY_DECIDED',
          ) =>
            l.substitutionOfferChanged,
          SubstitutionException(code: 'SUBSTITUTION_NOT_ELIGIBLE') =>
            l.substitutionOfferConflict,
          _ => l.substitutionSaveError,
        },
      );
      ref.invalidate(substitutionOfferProvider(_query));
    } finally {
      if (_current) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (trainerOverviewScope(ref.watch(authControllerProvider)) !=
        widget.scope) {
      return const AppSheet(children: []);
    }
    return PopScope(
      canPop: !_saving,
      child: ref
          .watch(substitutionOfferProvider(_query))
          .when(
            skipLoadingOnRefresh: true,
            loading: () => AppSheet(
              kicker: l.substitutionOfferSheetTitle,
              children: [
                Padding(
                  padding: EdgeInsets.all(context.ct.spacing.xl),
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ],
            ),
            error: (_, _) => AppSheet(
              kicker: l.substitutionOfferSheetTitle,
              children: [
                ClientErrorState(
                  text: l.substitutionOffersLoadError,
                  retryLabel: l.scheduleRetryButton,
                  onRetry: () =>
                      ref.invalidate(substitutionOfferProvider(_query)),
                  scrollable: false,
                ),
              ],
            ),
            data: _sheet,
          ),
    );
  }

  Widget _sheet(SubstitutionOffer offer) {
    final l = AppLocalizations.of(context);
    final ct = context.ct;
    final ended = !offer.canClaim && !offer.canWithdraw;
    return AppSheet(
      kicker: l.substitutionOfferSheetTitle,
      title: offer.title,
      subtitle: l.substitutionOfferAsks(offer.originalTrainer),
      footer: offer.canClaim
          ? AppButton.primary(
              key: const Key('claimSubstitution'),
              label: l.substitutionOfferClaim,
              loading: _saving,
              onPressed: _saving ? null : () => _act(offer, withdraw: false),
            )
          : null,
      children: [
        if (offer.canWithdraw)
          InfoStrip(
            key: const Key('substitutionClaimedStrip'),
            text: l.trainerScheduleOfferClaimed,
            horizontalPadding: ct.spacing.m,
            actionLabel: _saving
                ? l.substitutionSaving
                : l.substitutionWithdraw,
            onAction: _saving ? null : () => _act(offer, withdraw: true),
          ),
        SheetKeyValues(
          entries: [
            SheetKeyValues.text(l.trainerClassDate, classDate(offer.startsAt)),
            SheetKeyValues.text(l.trainerClassTime, offerTime(offer)),
            SheetKeyValues.text(
              l.classesRoom,
              offer.rooms.isEmpty ? l.classesRoomPending : offer.rooms,
            ),
            SheetKeyValues.text(l.trainerClassKind, _kind(l, offer.kind)),
            if (offer.substituteTrainer case final substitute?
                when offer.status != 'OPEN')
              SheetKeyValues.text(l.trainerClassLeads, substitute),
          ],
        ),
        if (offer.warnings.isNotEmpty && !ended)
          SheetWarning(l.substitutionAvailabilityWarning),
        if (offer.canClaim)
          SheetHint(
            offer.approvalRequired
                ? l.substitutionApprovalHint
                : l.substitutionAutomaticHint,
          ),
        if (ended)
          Padding(
            padding: EdgeInsets.only(top: ct.spacing.section),
            child: Text(
              _ending(l, offer),
              key: const Key('substitutionOfferState'),
              style: ct.text.body,
            ),
          ),
        if (offer.decisionNote case final note? when note.isNotEmpty)
          SheetWarning(note),
        if (_error case final error?)
          Padding(
            padding: EdgeInsets.only(top: ct.spacing.s),
            child: Text(
              error,
              key: const Key('substitutionOfferError'),
              style: ct.text.meta.copyWith(color: ct.colors.orangeText),
            ),
          ),
      ],
    );
  }

  static String _kind(AppLocalizations l, String kind) => switch (kind) {
    'PERSONAL_TRAINING' => l.eventKindPersonalTraining,
    'WORKSHOP' => l.eventKindWorkshop,
    'CONSULTATION' => l.eventKindConsultation,
    _ => l.eventKindClass,
  };

  /// What became of an offer the trainer can no longer act on, by its status.
  static String _ending(AppLocalizations l, SubstitutionOffer offer) =>
      switch (offer.status) {
        'OPEN' => unavailableLabel(l, offer.unavailableReason),
        'CLAIMED' => l.substitutionOfferPending,
        'APPROVED' => l.substitutionAcceptedHint,
        'REJECTED' => l.substitutionOfferRejected,
        'CANCELLED' => l.substitutionOfferWithdrawn,
        _ => l.substitutionOfferExpired,
      };
}
