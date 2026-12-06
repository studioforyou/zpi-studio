import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/app/push/push_notifications.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/features/communication/data/notifications_api.dart';
import 'package:mobile/features/communication/presentation/chat_format.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// The number of unread notifications for the active role, for the tab badge.
int watchUnreadNotifications(WidgetRef ref) {
  final auth = ref.watch(authControllerProvider);
  if (auth is! Authenticated) return 0;
  final session = auth.session;
  final scope = (
    accountId: session.accountId,
    role: session.activeRole.apiValue,
  );
  return ref.watch(unreadCountProvider(scope)).value?.count ?? 0;
}

/// Unread notifications that are not about messages, which the messages tab
/// badge adds to the unread messages.
int watchUnreadOtherNotifications(WidgetRef ref) {
  final auth = ref.watch(authControllerProvider);
  if (auth is! Authenticated) return 0;
  final session = auth.session;
  final scope = (
    accountId: session.accountId,
    role: session.activeRole.apiValue,
  );
  return ref.watch(unreadCountProvider(scope)).value?.others ?? 0;
}

/// The notification inbox for the active role, opened with the bell on the
/// messages tab. Mark all as read is in the top right corner.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = switch (ref.watch(authControllerProvider)) {
      Authenticated(:final session) => session,
      _ => null,
    };
    final scope = session == null
        ? null
        : (accountId: session.accountId, role: session.activeRole.apiValue);
    final unread = scope == null
        ? 0
        : ref.watch(unreadCountProvider(scope)).value?.count ?? 0;
    if (scope == null) return const SizedBox.shrink();
    return _ClientNotifications(
      scope: scope,
      unread: unread,
      onMarkAllRead: () => _markAllRead(context, ref, scope),
    );
  }

  Future<void> _markAllRead(
    BuildContext context,
    WidgetRef ref,
    InboxScope scope,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final error = AppLocalizations.of(context).notificationsMarkError;
    try {
      await ref.read(notificationsApiProvider).markAllRead(scope.role);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    }
    ref.read(pushNotificationsProvider).refresh();
  }
}

class _Inbox extends ConsumerStatefulWidget {
  const _Inbox({super.key, required this.scope});

  final InboxScope scope;

  @override
  ConsumerState<_Inbox> createState() => _InboxState();
}

class _InboxState extends ConsumerState<_Inbox> with WidgetsBindingObserver {
  int _page = 0;

  InboxQuery get _query => (scope: widget.scope, page: _page);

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
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    setState(() => _page = 0);
    ref.read(pushNotificationsProvider).refresh();
    try {
      await ref.read(inboxProvider((scope: widget.scope, page: 0)).future);
    } catch (_) {
      // The provider renders the error and keeps retry available.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    return ref
        .watch(inboxProvider(_query))
        .when(
          skipLoadingOnRefresh: false,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ClientErrorState(
            text: l10n.notificationsLoadError,
            retryLabel: l10n.notificationsRetry,
            onRetry: _refresh,
          ),
          data: (result) {
            final fresh = result.items.where((n) => n.isUnread).toList();
            final earlier = result.items.where((n) => !n.isUnread).toList();
            final now = DateTime.now();
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: sp.xl),
                children: [
                  if (result.items.isEmpty)
                    Padding(
                      padding: EdgeInsets.all(sp.page),
                      child: Text(
                        l10n.notificationsEmpty,
                        style: ct.text.body.copyWith(color: ct.colors.muted),
                      ),
                    ),
                  for (final (label, items) in [
                    (l10n.notificationsSectionNew, fresh),
                    (l10n.notificationsSectionEarlier, earlier),
                  ])
                    if (items.isNotEmpty) ...[
                      SectionLabel(label),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(top: ct.hairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final notification in items)
                              _ClientNotificationRow(
                                notification: notification,
                                now: now,
                                trainer:
                                    widget.scope.role ==
                                    AppRole.trainer.apiValue,
                              ),
                          ],
                        ),
                      ),
                    ],
                  if (result.totalPages > 1 || _page > 0)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: sp.page),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          AppButton.ghost(
                            label: l10n.notificationsNewer,
                            onPressed: _page > 0
                                ? () => setState(() => _page--)
                                : null,
                          ),
                          Text(
                            l10n.notificationsPage(
                              result.page + 1,
                              result.totalPages,
                            ),
                            style: ct.text.meta.copyWith(
                              color: ct.colors.muted,
                            ),
                          ),
                          AppButton.ghost(
                            label: l10n.notificationsOlder,
                            onPressed: _page + 1 < result.totalPages
                                ? () => setState(() => _page++)
                                : null,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        );
  }
}

/// When a notification came: "dziś, 9:30", "wczoraj, …" or the date.
String _when(AppLocalizations l10n, DateTime at) {
  final now = DateTime.now();
  final time = DateFormat('HH:mm').format(at);
  final day = DateTime(at.year, at.month, at.day);
  final today = DateTime(now.year, now.month, now.day);
  if (day == today) return l10n.notificationsToday(time);
  if (day == today.subtract(const Duration(days: 1))) {
    return l10n.notificationsYesterday(time);
  }
  return DateFormat('d.MM.yyyy, HH:mm').format(at);
}

/// The inbox of the client and the trainer (#281): "‹ Wstecz" with "Oznacz
/// jako przeczytane", the title, then new and earlier notifications.
class _ClientNotifications extends StatelessWidget {
  const _ClientNotifications({
    required this.scope,
    required this.unread,
    required this.onMarkAllRead,
  });

  final InboxScope scope;
  final int unread;
  final VoidCallback onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SubPageHeader(
            backLabel: l10n.commonBack,
            title: l10n.notificationsTitle,
            backTrailing: Semantics(
              button: true,
              enabled: unread > 0,
              label: l10n.notificationsMarkAllRead,
              excludeSemantics: true,
              child: InkWell(
                onTap: unread > 0 ? onMarkAllRead : null,
                child: Container(
                  constraints: BoxConstraints(minHeight: ct.sizes.tapTarget),
                  padding: EdgeInsets.symmetric(horizontal: sp.s),
                  alignment: Alignment.centerRight,
                  child: Text(
                    l10n.notificationsMarkAllReadShort,
                    style: ct.text.meta.copyWith(
                      color: unread > 0 ? c.ink : c.faint,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _Inbox(key: ValueKey(scope), scope: scope),
          ),
        ],
      ),
    );
  }
}

/// One notification in the client's inbox: what it is about, the title with
/// an unread mark, two lines of text, a deadline to confirm a place and the
/// time. Tapping opens what it is about, or the full text when there is
/// nothing to open; a long press always shows the full text.
class _ClientNotificationRow extends ConsumerWidget {
  const _ClientNotificationRow({
    required this.notification,
    required this.now,
    required this.trainer,
  });

  final AppNotification notification;
  final DateTime now;

  /// In the trainer's inbox: their kinds, and what a tap opens.
  final bool trainer;

  Map<String, String> get _data => notificationOpenData(notification, trainer);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final type = notification.type;
    // Kind labels are grey; orange is kept for what changes a class or
    // waits for an answer (a freed place to confirm). For the trainer that is
    // a change to a class they run.
    final (kicker, attention) = switch (type) {
      'SUBSTITUTION_AVAILABLE' ||
      'SUBSTITUTION_ASSIGNED' ||
      'SUBSTITUTION_CLAIM_REJECTED' ||
      'SUBSTITUTION_COVERED' ||
      'SUBSTITUTION_CLOSED' => (l10n.notificationsKindSubstitutions, false),
      'TIME_OFF_APPROVED' ||
      'TIME_OFF_REJECTED' ||
      'TIME_OFF_CANCELLED' => (l10n.notificationsKindTimeOff, false),
      'CLASS_AUTO_CANCELLED' => (l10n.notificationsKindCancelled, true),
      'WAITLIST_PLACE_OFFERED' => (l10n.notificationsKindOffer, true),
      'WAITLIST_PLACE_GRANTED' => (l10n.notificationsKindGranted, false),
      'CLASS_CHANGED' => (l10n.notificationsKindChanged, true),
      'CLASS_CANCELLED' => (l10n.notificationsKindCancelled, true),
      'CLASS_REMINDER' => (l10n.notificationsKindReminder, false),
      'CLASS_BOOKING_OPENED' => (l10n.notificationsKindBooking, false),
      'PASS_EXPIRING' ||
      'PASS_LAST_ENTRY_USED' => (l10n.notificationsKindPass, false),
      'NEW_MESSAGE' => (l10n.notificationsKindMessage, false),
      // A studio announcement (#157): marketing ones are labelled "Oferta".
      'ANNOUNCEMENT' => (
        notification.data['marketing'] == 'true'
            ? l10n.notificationsOffer
            : l10n.notificationsStudioAnnouncement,
        false,
      ),
      _ => (l10n.notificationsKindStudio, false),
    };
    final deadline = type == 'WAITLIST_PLACE_OFFERED'
        ? DateTime.tryParse(
            notification.data['offerExpiresAt'] ?? '',
          )?.toLocal()
        : null;
    final opens = notificationOpensScreen(_data, trainer: trainer);
    final push = ref.read(pushNotificationsProvider);
    return InkWell(
      onTap: opens
          ? () => push.open(_data)
          : () => _showClientFullText(context, ref, notification, now, trainer),
      onLongPress: () =>
          _showClientFullText(context, ref, notification, now, trainer),
      child: Container(
        padding: EdgeInsets.fromLTRB(sp.page, sp.l - sp.xxs, sp.page, sp.l),
        decoration: BoxDecoration(border: Border(bottom: ct.hairline)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kicker,
                    style: ct.text.kicker.copyWith(
                      color: attention ? c.orange : c.muted,
                    ),
                  ),
                  SizedBox(height: sp.xxs + 1),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          notification.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: ct.text.rowTitle,
                        ),
                      ),
                      if (notification.isUnread) ...[
                        SizedBox(width: sp.s),
                        SizedBox.square(
                          dimension: ct.sizes.unreadDot,
                          child: ColoredBox(color: c.orange),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: sp.xxs + 1),
                  Text(
                    notification.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ct.text.meta.copyWith(color: c.muted),
                  ),
                  if (deadline != null) ...[
                    SizedBox(height: sp.s),
                    _DeadlineTag(at: deadline, now: now),
                  ],
                ],
              ),
            ),
            SizedBox(width: sp.m),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatListTime(notification.createdAt, l10n, now),
                  style: ct.text.caption.copyWith(color: c.muted),
                ),
                if (opens) ...[
                  SizedBox(height: sp.s),
                  Icon(
                    Icons.chevron_right,
                    size: ct.sizes.icon,
                    color: c.faint,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Potwierdź do 16:54" in orange, or the past deadline in gray.
class _DeadlineTag extends StatelessWidget {
  const _DeadlineTag({required this.at, required this.now});

  final DateTime at;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final upcoming = at.isAfter(now);
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    final time = DateFormat(sameDay ? 'HH:mm' : 'd.MM, HH:mm').format(at);
    final color = upcoming ? c.orange : c.muted;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: ct.spacing.s,
        vertical: ct.spacing.xxs,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: ct.shape.hairline),
      ),
      child: Text(
        upcoming
            ? l10n.notificationsConfirmBy(time)
            : l10n.notificationsDeadlineAt(time),
        style: ct.text.kicker.copyWith(color: color),
      ),
    );
  }
}

/// The whole notification in a sheet; reading it marks it as read.
void _showClientFullText(
  BuildContext context,
  WidgetRef ref,
  AppNotification notification,
  DateTime now,
  bool trainer,
) {
  final push = ref.read(pushNotificationsProvider);
  final l10n = AppLocalizations.of(context);
  if (notification.isUnread) unawaited(push.markRead(notification.id));
  final data = notificationOpenData(notification, trainer);
  final opens = notificationOpensScreen(data, trainer: trainer);
  final announcement = notification.type == 'ANNOUNCEMENT';
  final marketing = notification.data['marketing'] == 'true';
  showAppSheet<void>(
    context,
    builder: (sheetContext) {
      final ct = sheetContext.ct;
      final c = ct.colors;
      final sp = ct.spacing;
      return AppSheet(
        kicker: announcement
            ? marketing
                  ? l10n.notificationsOffer
                  : l10n.notificationsStudioAnnouncement
            : l10n.notificationsFullText,
        title: notification.title,
        titleSmall: true,
        children: [
          // Who a studio announcement was sent to (#157).
          if (announcement)
            if (notification.data['audience'] case final audience?) ...[
              SizedBox(height: sp.xs),
              Text(audience, style: ct.text.meta.copyWith(color: c.muted)),
            ],
          SizedBox(height: sp.m),
          Text(notification.body, style: ct.text.body),
          SizedBox(height: sp.m),
          Text(
            [
              _when(l10n, notification.createdAt),
              if (announcement) ?notification.data['author'],
            ].join(' · '),
            style: ct.text.meta.copyWith(color: c.muted),
          ),
          if (announcement && marketing)
            SheetWarning(l10n.notificationsMarketingHint),
          if (opens) ...[
            SizedBox(height: sp.l),
            AppButton.primary(
              label: switch (notification.type) {
                'NEW_MESSAGE' => l10n.notificationsOpenConversation,
                'PASS_EXPIRING' ||
                'PASS_LAST_ENTRY_USED' => l10n.notificationsOpenPasses,
                'TIME_OFF_APPROVED' ||
                'TIME_OFF_REJECTED' ||
                'TIME_OFF_CANCELLED' => l10n.notificationsOpenTimeOff,
                _ => l10n.notificationsOpenClass,
              },
              onPressed: () {
                Navigator.of(sheetContext).pop();
                push.open(data);
              },
            ),
          ],
        ],
      );
    },
  );
}

/// What opening [notification] passes on: its data, id and type, and for
/// the trainer the role, so a class change opens the trainer's schedule.
Map<String, String> notificationOpenData(
  AppNotification notification,
  bool trainer,
) => {
  if (trainer) 'role': AppRole.trainer.apiValue,
  ...notification.data,
  'notificationId': notification.id,
  'type': notification.type,
};
