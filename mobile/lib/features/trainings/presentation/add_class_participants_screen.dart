import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/features/trainings/data/class_booking_api.dart';
import 'package:mobile/features/trainings/data/event_participants_api.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/presentation/new_cooperation_screen.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Lets the trainer find active clients and book them, one after another, on
/// a group class they run or assist, e.g. people who asked to join outside
/// the app's own booking.
class AddClassParticipantsScreen extends ConsumerStatefulWidget {
  const AddClassParticipantsScreen({required this.query, super.key});

  /// The trainer's account and the class.
  final EventParticipantsQuery query;

  /// How long typing must pause before the search is sent.
  static const searchDelay = Duration(milliseconds: 300);

  @override
  ConsumerState<AddClassParticipantsScreen> createState() =>
      _AddClassParticipantsScreenState();
}

class _AddClassParticipantsScreenState
    extends ConsumerState<AddClassParticipantsScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(AddClassParticipantsScreen.searchDelay, () {
      if (mounted) {
        setState(() => _query = value.trim());
      }
    });
  }

  Future<void> _open(CustomerSummary customer) async {
    final booked = await showAppSheet<bool>(
      context,
      builder: (_) => ClientFormTheme(
        child: _BookingSheet(
          query: (
            accountId: widget.query.accountId,
            eventId: widget.query.eventId,
            customerId: customer.id,
          ),
          customer: customer,
        ),
      ),
    );
    if (booked != true || !mounted) return;
    // The class's participants, and so the occupancy, change.
    ref.invalidate(eventAttendanceProvider(widget.query));
    ref.invalidate(ownScheduleEventProvider(widget.query));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context).classBookingBooked(customer.displayName),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final bookedIds = {
      for (final participant
          in ref
                  .watch(eventAttendanceProvider(widget.query))
                  .value
                  ?.participants ??
              const <EventParticipant>[])
        participant.customerId,
    };
    final provider = customerSearchProvider(_query);
    return ClientFormTheme(
      child: Scaffold(
        backgroundColor: ct.colors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubPageHeader(
              backLabel: l10n.commonBack,
              title: l10n.classBookingAdd,
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(sp.page, sp.s, sp.page, 0),
              child: TextField(
                key: const Key('classBookingSearch'),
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
                                : l10n.newCooperationResults(customers.length),
                            style: ct.text.meta,
                          ),
                        ),
                        for (final (i, customer) in customers.indexed)
                          _CustomerRow(
                            customer,
                            booked: bookedIds.contains(customer.id),
                            last: i == customers.length - 1,
                            onTap: () => _open(customer),
                          ),
                      ],
                    ),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A client found by the search: initials, name, who they are and whether
/// they are already on the class. Booked clients cannot be opened.
class _CustomerRow extends StatelessWidget {
  const _CustomerRow(
    this.customer, {
    required this.booked,
    required this.last,
    required this.onTap,
  });

  final CustomerSummary customer;
  final bool booked;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final birthDate = customer.birthDate;
    final subtitle = [
      if (customer.isChild)
        childDescription(l10n, customer)
      else if (birthDate != null)
        l10n.traineesBirthDate(formatBirthDate(birthDate))
      else
        l10n.traineesAdult,
      if (booked) l10n.classBookingAlreadyBooked,
    ].join(' · ');
    return Semantics(
      button: !booked,
      enabled: !booked,
      child: InkWell(
        key: Key('classBookingCustomer-${customer.id}'),
        onTap: booked ? null : onTap,
        child: Container(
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
                background: booked ? c.faint : c.primary,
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
                      style: booked
                          ? ct.text.rowTitle.copyWith(color: c.muted)
                          : ct.text.rowTitle,
                    ),
                    Text(subtitle, style: ct.text.meta),
                  ],
                ),
              ),
              SizedBox(width: sp.m),
              Icon(
                booked ? Icons.check : Icons.add,
                color: booked ? c.faint : c.ink,
                size: ct.sizes.icon,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Whether the client can be booked, on the rules of their own booking, and
/// the pass to charge. Pops `true` once the client is booked.
class _BookingSheet extends ConsumerStatefulWidget {
  const _BookingSheet({required this.query, required this.customer});

  final BookingOptionsQuery query;
  final CustomerSummary customer;

  @override
  ConsumerState<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends ConsumerState<_BookingSheet> {
  final _reasonController = TextEditingController();
  String? _passId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final provider = bookingOptionsProvider(widget.query);
    final options = ref.watch(provider);
    final bookable = switch (options) {
      AsyncData(:final value) when !options.isLoading =>
        value.allowed && value.eligiblePasses.isNotEmpty,
      _ => false,
    };
    // A single eligible pass is chosen for the trainer.
    final passes = options.value?.eligiblePasses ?? const <EligiblePass>[];
    final passId = _passId ?? (passes.length == 1 ? passes.single.id : null);
    return AppSheet(
      title: widget.customer.displayName,
      subtitle: widget.customer.isChild
          ? childDescription(l10n, widget.customer)
          : null,
      footer: bookable
          ? AppButton.primary(
              key: const Key('classBookingSubmit'),
              label: l10n.classBookingSubmit,
              loading: _saving,
              onPressed: !_saving && passId != null
                  ? () => _book(passId)
                  : null,
            )
          : null,
      children: options.when(
        skipLoadingOnRefresh: false,
        loading: () => [
          Padding(
            padding: EdgeInsets.only(top: sp.l),
            child: Row(
              spacing: sp.m,
              children: [
                SizedBox.square(
                  dimension: ct.sizes.icon,
                  child: CircularProgressIndicator(
                    strokeWidth: ct.shape.tabIndicator,
                  ),
                ),
                Text(l10n.classBookingChecking, style: ct.text.meta),
              ],
            ),
          ),
        ],
        error: (_, _) => [
          SheetWarning(l10n.classBookingOptionsError),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton.ghost(
              label: l10n.scheduleRetryButton,
              onPressed: () => ref.invalidate(provider),
            ),
          ),
        ],
        data: (options) => _options(context, options, passId),
      ),
    );
  }

  List<Widget> _options(
    BuildContext context,
    BookingOptions options,
    String? passId,
  ) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final passes = options.eligiblePasses;
    if (!options.allowed || passes.isEmpty) {
      return [SheetWarning(blockedReason(l10n, options.reason))];
    }
    Widget label(String text) => Padding(
      padding: EdgeInsets.only(top: sp.l, bottom: sp.s),
      child: Text(text, style: ct.text.fieldLabelAbove),
    );
    return [
      if (switch (options.waitlistStatus) {
            'WAITING' => l10n.classBookingWaiting,
            'OFFERED' => l10n.classBookingOffered,
            _ => null,
          }
          case final note?)
        SheetHint(note),
      label(l10n.classBookingPass),
      ChoiceOptions<String>(
        options: [
          for (final pass in passes)
            ChoiceOption(
              value: pass.id,
              title: _passLabel(l10n, pass),
              subtitle: pass.validUntil == null
                  ? null
                  : l10n.classBookingPassValidUntil(
                      formatBirthDate(pass.validUntil!),
                    ),
              enabled: !_saving,
            ),
        ],
        selected: passId,
        onChanged: (value) {
          if (!_saving) setState(() => _passId = value);
        },
      ),
      label(l10n.classBookingReason),
      TextField(
        key: const Key('classBookingReason'),
        controller: _reasonController,
        enabled: !_saving,
        maxLength: 500,
        minLines: 1,
        maxLines: 3,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: l10n.classBookingReasonHint,
          counterText: '',
        ),
      ),
      Padding(
        padding: EdgeInsets.only(top: sp.m),
        child: Text(l10n.classBookingHistoryNote, style: ct.text.meta),
      ),
      // A rejection that leaves the client bookable, e.g. a pass that changed;
      // otherwise the reloaded options say why the client cannot be booked.
      if (_error case final error?) SheetWarning(error),
    ];
  }

  Future<void> _book(String passId) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(classBookingApiProvider)
          .book(
            widget.query.eventId,
            customerId: widget.query.customerId,
            passId: passId,
            reason: _reasonController.text,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final code = error is ClassBookingException ? error.code : null;
      setState(() {
        _saving = false;
        _error = switch (error) {
          ClassBookingException(
            code: 'PASS_NOT_USABLE' ||
                'PASS_ENTRIES_EXHAUSTED' ||
                'PASS_SERVICE_MISMATCH',
          ) =>
            l10n.classBookingErrorPass,
          ClassBookingException(statusCode: 404) =>
            l10n.classBookingErrorNotFound,
          ClassBookingException(statusCode: null) =>
            l10n.classBookingErrorNetwork,
          // A rule the booking breaks now, e.g. the class filled up
          // meanwhile.
          ClassBookingException(statusCode: 409 || 422) => blockedReason(
            l10n,
            code,
          ),
          _ => l10n.classBookingErrorUnknown,
        };
        if (code != null) {
          // The conditions changed meanwhile: show the current ones.
          _passId = null;
          ref.invalidate(bookingOptionsProvider(widget.query));
        }
      });
    }
  }

  static String _passLabel(AppLocalizations l10n, EligiblePass pass) =>
      switch (pass.entriesRemaining) {
        final entries? => l10n.classBookingPassLabel(pass.productName, entries),
        null => pass.productName,
      };
}

/// Why the client cannot be booked on the class, by the backend's reason
/// code; the same rules apply as to the client's own booking.
String blockedReason(AppLocalizations l10n, String? reason) => switch (reason) {
  'ALREADY_RESERVED' => l10n.classBookingBlockedReserved,
  'CUSTOMER_NOT_ACTIVE' => l10n.classBookingBlockedInactive,
  'EVENT_NOT_BOOKABLE' => l10n.classBookingBlockedNotBookable,
  'BOOKING_NOT_OPEN' => l10n.classBookingBlockedNotOpen,
  'BOOKING_CLOSED' => l10n.classBookingBlockedClosed,
  'CLASS_FULL' => l10n.classBookingBlockedFull,
  'SERVICE_TYPE_UNAVAILABLE' => l10n.classBookingBlockedServiceUnavailable,
  'AGE_RESTRICTION' => l10n.classBookingBlockedAge,
  'REQUIRED_DOCUMENTS_MISSING' => l10n.classBookingBlockedDocuments,
  'NO_ELIGIBLE_PASS' => l10n.classBookingBlockedNoPass,
  _ => l10n.classBookingBlockedOther,
};
