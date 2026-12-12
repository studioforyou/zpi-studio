import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/auth/session.dart';
import 'package:mobile/features/trainings/data/group_classes_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

Session? clientSession(AuthState state) => switch (state) {
  Authenticated(:final session) when session.activeRole == AppRole.client =>
    session,
  _ => null,
};

BookingScope? bookingScope(AuthState state) {
  final session = clientSession(state);
  final profileId = session?.activeProfileId;
  return session == null || profileId == null
      ? null
      : (accountId: session.accountId, profileId: profileId);
}

bool isCurrentBookingScope(WidgetRef ref, BookingScope scope) =>
    ownsBookingScope(ref.read(authControllerProvider), scope);

/// Whether [scope] is the active profile or another profile of the signed-in
/// account (a family member booked from the calendar).
bool ownsBookingScope(AuthState state, BookingScope scope) {
  final active = bookingScope(state);
  if (active == null) return false;
  if (active == scope) return true;
  final session = clientSession(state);
  return session != null &&
      scope.accountId == active.accountId &&
      session.profiles.any((profile) => profile.id == scope.profileId);
}

String classDate(DateTime date) => DateFormat('EEEE d MMMM', 'pl').format(date);
String classDateTime(DateTime date) =>
    DateFormat('dd.MM.yyyy, HH:mm', 'pl').format(date);
String classReason(AppLocalizations l10n, String? reason) => switch (reason) {
  'ALREADY_RESERVED' => l10n.classesReserved,
  'EVENT_NOT_BOOKABLE' => l10n.classesNotBookable,
  'BOOKING_NOT_OPEN' => l10n.classesBookingNotOpen,
  'BOOKING_CLOSED' => l10n.classesBookingClosed,
  'CLASS_FULL' => l10n.classesFull,
  'AGE_RESTRICTION' => l10n.classesAgeRestriction,
  'GROUP_MEMBERSHIP_REQUIRED' => l10n.classesGroupRequired,
  'REQUIRED_DOCUMENTS_MISSING' => l10n.classesDocumentsRequired,
  'NO_ELIGIBLE_PASS' => l10n.classesNoEligiblePass,
  'MAKEUP_CREDIT_NOT_AVAILABLE' => l10n.makeupUnavailable,
  'MAKEUP_CREDIT_NOT_USABLE' => l10n.makeupNotUsable,
  'PASS_NOT_USABLE' ||
  'PASS_ENTRIES_EXHAUSTED' ||
  'PASS_SERVICE_MISMATCH' => l10n.classesNoEligiblePass,
  'CANCELLATION_NOT_ALLOWED' => l10n.classesCancellationNotAllowed,
  'CANCELLATION_TERMS_UNAVAILABLE' => l10n.classesCancellationNotAllowed,
  'SERVICE_TYPE_UNAVAILABLE' => l10n.classesNotBookable,
  'FREE_CANCELLATION_EXPIRED' => l10n.classesFreeCancellationExpired,
  'EVENT_ALREADY_STARTED' => l10n.classesAlreadyStarted,
  'RESERVATION_NOT_ACTIVE' => l10n.classesReservationInactive,
  'CUSTOMER_NOT_ACTIVE' => l10n.classesProfileInactive,
  'WAITLIST_DISABLED' => l10n.classesWaitlistDisabled,
  'CLASS_NOT_FULL' => l10n.classesWaitlistPlaceFreed,
  'WAITLIST_ALREADY_JOINED' => l10n.classesWaitlistJoined,
  'WAITLIST_ENTRY_NOT_WAITING' => l10n.classesWaitlistNotWaiting,
  'WAITLIST_OFFER_EXPIRED' => l10n.classesWaitlistOfferExpired,
  'WAITLIST_ENTRY_NOT_OFFERED' => l10n.classesWaitlistOfferGone,
  _ => l10n.classesActionFailed,
};

/// The selected participant's waiting entry worth marking on a calendar
/// tile: only before a class that can still give them a place.
ClassWaitlistEntry? classWaitingEntry(GroupClass event, {DateTime? now}) {
  final entry = event.waitlist.ownEntry;
  if (entry == null ||
      !entry.isOpen ||
      event.isReserved ||
      event.status == 'CANCELLED' ||
      !(now ?? DateTime.now()).isBefore(event.startsAt)) {
    return null;
  }
  return entry;
}

class ClassMessage extends StatelessWidget {
  const ClassMessage(this.text, {super.key, this.icon = Icons.event_outlined});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
    child: Column(
      spacing: 12,
      children: [
        Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
        Text(text, textAlign: TextAlign.center),
      ],
    ),
  );
}

class ClassesLoadError extends StatelessWidget {
  const ClassesLoadError({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ClientErrorState(
      text: l10n.classesLoadError,
      retryLabel: l10n.scheduleRetryButton,
      onRetry: onRetry,
    );
  }
}
