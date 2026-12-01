import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/push/notification_permission.dart';
import 'package:mobile/features/communication/data/notification_preferences_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

/// Profile → Powiadomienia: for each kind of notification of the active role,
/// whether it shows on the phone screen and whether it is kept in the app.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Coming back from the phone's settings may have unblocked notifications.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(notificationsBlockedProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = switch (ref.watch(authControllerProvider)) {
      Authenticated(:final session) => session,
      _ => null,
    };
    final role = session?.activeRole;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.notificationSettingsTitle)),
      body: session == null || role == null
          ? const SizedBox()
          : _Body(
              scope: (accountId: session.accountId, role: role.apiValue),
              groups: role == AppRole.trainer ? trainerGroups : clientGroups,
            ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.scope, required this.groups});

  final NotificationPreferencesScope scope;
  final List<NotificationGroup> groups;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final preferences = ref.watch(notificationPreferencesProvider(scope));
    return switch (preferences) {
      AsyncData(:final value) => _List(
        scope: scope,
        groups: groups,
        preferences: {for (final item in value) item.type: item},
      ),
      AsyncError() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.notificationSettingsLoadError),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () =>
                    ref.invalidate(notificationPreferencesProvider(scope)),
                child: Text(l10n.notificationSettingsRetry),
              ),
            ],
          ),
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

class _List extends ConsumerWidget {
  const _List({
    required this.scope,
    required this.groups,
    required this.preferences,
  });

  final NotificationPreferencesScope scope;
  final List<NotificationGroup> groups;
  final Map<String, NotificationPreference> preferences;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final blocked = ref.watch(notificationsBlockedProvider).value ?? false;
    final children = <Widget>[];
    for (final group in groups) {
      final rows = [
        for (final row in group.rows)
          if (row.types.any(preferences.containsKey)) row,
      ];
      if (rows.isEmpty) continue;
      children.add(_SectionHeader(group.title(l10n)));
      for (final row in rows) {
        children.add(
          _PreferenceRow(
            row: row,
            items: [for (final type in row.types) ?preferences[type]],
            onChanged: (push, inApp) =>
                _change(context, ref, row, push: push, inApp: inApp),
          ),
        );
      }
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (blocked) const _BlockedBanner(),
        const _ColumnHeader(),
        if (children.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.notificationSettingsEmpty),
          )
        else
          ...children,
      ],
    );
  }

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    NotificationRow row, {
    required bool push,
    required bool inApp,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(
      notificationPreferencesProvider(scope).notifier,
    );
    final before = [for (final type in row.types) ?preferences[type]];
    try {
      await controller.change(row.types, push: push, inApp: inApp);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(l10n.notificationSettingsSaved),
            action: SnackBarAction(
              label: l10n.notificationSettingsUndo,
              onPressed: () => _undo(controller, before, messenger, l10n),
            ),
          ),
        );
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(l10n.notificationSettingsSaveError)),
        );
    }
  }

  static Future<void> _undo(
    NotificationPreferencesController controller,
    List<NotificationPreference> before,
    ScaffoldMessengerState messenger,
    AppLocalizations l10n,
  ) async {
    if (before.isEmpty) return;
    try {
      // A row's types share their values, as the app always sets them together.
      await controller.change(
        [for (final item in before) item.type],
        push: before.every((item) => item.push),
        inApp: before.every((item) => item.inApp),
      );
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.notificationSettingsSaveError)),
      );
    }
  }
}

/// Width of one switch column.
const _columnWidth = 64.0;

class _ColumnHeader extends StatelessWidget {
  const _ColumnHeader();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final style = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget column(IconData icon, String label) => SizedBox(
      width: _columnWidth,
      child: Column(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 2),
          Text(label, style: style, textAlign: TextAlign.center),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          const Spacer(),
          column(Icons.smartphone, l10n.notificationSettingsPhone),
          column(Icons.notifications_none, l10n.notificationSettingsApp),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _PreferenceRow extends StatelessWidget {
  const _PreferenceRow({
    required this.row,
    required this.items,
    required this.onChanged,
  });

  final NotificationRow row;
  final List<NotificationPreference> items;
  final void Function(bool push, bool inApp) onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final push = items.every((item) => item.push);
    final inApp = items.every((item) => item.inApp);
    final off = !push && !inApp;
    final title = row.title(l10n);
    final subtitle = off
        ? l10n.notificationSettingsOff
        : row.subtitle(l10n, items);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: off ? theme.colorScheme.onSurfaceVariant : null,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: off
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: _columnWidth,
            child: Semantics(
              label: l10n.notificationSettingsPhoneSwitch(title),
              child: Switch(
                key: Key('push-${row.types.first}'),
                value: push,
                onChanged: (value) => onChanged(value, inApp),
              ),
            ),
          ),
          SizedBox(
            width: _columnWidth,
            child: Semantics(
              label: l10n.notificationSettingsAppSwitch(title),
              child: Switch(
                key: Key('app-${row.types.first}'),
                value: inApp,
                onChanged: (value) => onChanged(push, value),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlockedBanner extends ConsumerWidget {
  const _BlockedBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final permission = ref.watch(notificationPermissionProvider);
    final colors = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.notifications_off, color: colors.error),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.notificationSettingsBlockedTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.notificationSettingsBlockedBody,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
                if (permission.canOpenSettings)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                    ),
                    onPressed: () => permission.openSettings(),
                    child: Text(l10n.notificationSettingsOpenPhoneSettings),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One switch row: one or more notification types set together.
class NotificationRow {
  const NotificationRow({
    required this.types,
    required this.title,
    this.hint,
    this.showsLeadTimes = false,
  });

  final List<String> types;
  final String Function(AppLocalizations) title;
  final String Function(AppLocalizations)? hint;

  /// A reminder: the subtitle says how long before the start it comes.
  final bool showsLeadTimes;

  String? subtitle(AppLocalizations l10n, List<NotificationPreference> items) {
    if (showsLeadTimes) {
      final minutes = {
        for (final item in items) ...item.leadTimesMinutes,
      }.toList()..sort((a, b) => b.compareTo(a));
      if (minutes.isNotEmpty) {
        return l10n.notificationSettingsLeadTimes(
          leadTimesLabel(l10n, minutes),
        );
      }
    }
    return hint?.call(l10n);
  }
}

class NotificationGroup {
  const NotificationGroup({required this.title, required this.rows});

  final String Function(AppLocalizations) title;
  final List<NotificationRow> rows;
}

/// e.g. "24 godz. i 2 godz." for 1440 and 120 minutes; days from two days up.
String leadTimesLabel(AppLocalizations l10n, List<int> minutes) {
  final labels = [
    for (final value in minutes)
      if (value >= 2880 && value % 1440 == 0)
        l10n.notificationSettingsDays(value ~/ 1440)
      else if (value % 60 == 0)
        l10n.notificationSettingsHours(value ~/ 60)
      else
        l10n.notificationSettingsMinutes(value),
  ];
  if (labels.length == 1) return labels.single;
  return '${labels.sublist(0, labels.length - 1).join(', ')} '
      '${l10n.notificationSettingsAnd} ${labels.last}';
}

final clientGroups = [
  NotificationGroup(
    title: (l10n) => l10n.notificationSettingsSectionClasses,
    rows: [
      NotificationRow(
        types: const ['CLASS_REMINDER'],
        title: (l10n) => l10n.notificationSettingsReminder,
        showsLeadTimes: true,
      ),
      NotificationRow(
        types: const ['CLASS_CHANGED', 'CLASS_CANCELLED'],
        title: (l10n) => l10n.notificationSettingsChanges,
        hint: (l10n) => l10n.notificationSettingsChangesClientHint,
      ),
      NotificationRow(
        types: const ['WAITLIST_PLACE_OFFERED', 'WAITLIST_PLACE_GRANTED'],
        title: (l10n) => l10n.notificationSettingsWaitlist,
        hint: (l10n) => l10n.notificationSettingsWaitlistHint,
      ),
      NotificationRow(
        types: const ['CLASS_BOOKING_OPENED'],
        title: (l10n) => l10n.notificationSettingsBookingOpened,
        hint: (l10n) => l10n.notificationSettingsBookingOpenedHint,
      ),
    ],
  ),
  NotificationGroup(
    title: (l10n) => l10n.notificationSettingsSectionPasses,
    rows: [
      NotificationRow(
        types: const ['PASS_EXPIRING', 'PASS_LAST_ENTRY_USED'],
        title: (l10n) => l10n.notificationSettingsPassEnd,
      ),
    ],
  ),
  NotificationGroup(
    title: (l10n) => l10n.notificationSettingsSectionMessages,
    rows: [
      NotificationRow(
        types: const ['NEW_MESSAGE'],
        title: (l10n) => l10n.notificationSettingsMessages,
      ),
      NotificationRow(
        types: const ['ANNOUNCEMENT'],
        title: (l10n) => l10n.notificationSettingsAnnouncements,
        hint: (l10n) => l10n.notificationSettingsAnnouncementsClientHint,
      ),
    ],
  ),
];

final trainerGroups = [
  NotificationGroup(
    title: (l10n) => l10n.notificationSettingsSectionClasses,
    rows: [
      NotificationRow(
        types: const [
          'CLASS_CHANGED',
          'CLASS_CANCELLED',
          'CLASS_AUTO_CANCELLED',
        ],
        title: (l10n) => l10n.notificationSettingsChanges,
        hint: (l10n) => l10n.notificationSettingsChangesTrainerHint,
      ),
    ],
  ),
  NotificationGroup(
    title: (l10n) => l10n.notificationSettingsSectionSubstitutions,
    rows: [
      NotificationRow(
        types: const ['SUBSTITUTION_AVAILABLE'],
        title: (l10n) => l10n.notificationSettingsSubstitutionsAvailable,
        hint: (l10n) => l10n.notificationSettingsSubstitutionsAvailableHint,
      ),
      NotificationRow(
        types: const [
          'SUBSTITUTION_COVERED',
          'SUBSTITUTION_ASSIGNED',
          'SUBSTITUTION_CLAIM_REJECTED',
          'SUBSTITUTION_CLOSED',
        ],
        title: (l10n) => l10n.notificationSettingsSubstitutionDecisions,
        hint: (l10n) => l10n.notificationSettingsSubstitutionDecisionsHint,
      ),
    ],
  ),
  NotificationGroup(
    title: (l10n) => l10n.notificationSettingsSectionTimeOff,
    rows: [
      NotificationRow(
        types: const [
          'TIME_OFF_APPROVED',
          'TIME_OFF_REJECTED',
          'TIME_OFF_CANCELLED',
        ],
        title: (l10n) => l10n.notificationSettingsTimeOff,
        hint: (l10n) => l10n.notificationSettingsTimeOffHint,
      ),
    ],
  ),
  NotificationGroup(
    title: (l10n) => l10n.notificationSettingsSectionMessages,
    rows: [
      NotificationRow(
        types: const ['NEW_MESSAGE'],
        title: (l10n) => l10n.notificationSettingsMessages,
      ),
      NotificationRow(
        types: const ['ANNOUNCEMENT'],
        title: (l10n) => l10n.notificationSettingsAnnouncements,
      ),
    ],
  ),
];
