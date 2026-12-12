import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/features/communication/presentation/notifications_screen.dart';
import 'package:mobile/app/theme/client/client_theme_config.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// One tab of a role's shell: its navigation bar entry.
class ShellDestination {
  const ShellDestination({required this.icon, required this.label, this.badge});

  final IconData icon;
  final String Function(AppLocalizations) label;

  /// A number shown on the tab's icon (e.g. unread notifications); hidden
  /// when 0.
  final int Function(WidgetRef)? badge;
}

/// A role's tabs with the redesigned navigation bar (#281), for clients and
/// trainers.
class ClientShell extends ConsumerWidget {
  const ClientShell({
    super.key,
    required this.navigationShell,
    required this.destinations,
  });

  final StatefulNavigationShell navigationShell;
  final List<ShellDestination> destinations;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: AppNavBar(
        currentIndex: navigationShell.currentIndex,
        // Every tab opens at its start, never where it was left.
        onTap: (i) => navigationShell.goBranch(i, initialLocation: true),
        items: [
          for (final destination in destinations) _item(ref, l10n, destination),
        ],
      ),
    );
  }

  static AppNavItem _item(
    WidgetRef ref,
    AppLocalizations l10n,
    ShellDestination destination,
  ) {
    final count = destination.badge?.call(ref) ?? 0;
    final label = destination.label(l10n);
    return AppNavItem(
      icon: destination.icon,
      label: label,
      badge: count,
      semanticLabel: count > 0
          ? '$label, ${l10n.notificationsUnread(count)}'
          : null,
    );
  }
}

/// The header of a tab: its title, the tab's own [actions] and the bell with
/// the count of unread notifications, which opens the notifications of the
/// active role. Use it as a scaffold's `appBar`.
class ClientTabHeader extends ConsumerWidget implements PreferredSizeWidget {
  const ClientTabHeader({
    super.key,
    required this.title,
    this.actions = const [],
  });

  final String title;
  final List<Widget> actions;

  @override
  Size get preferredSize =>
      Size.fromHeight(clientThemeConfig.sizes.headerHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final unread = watchUnreadNotifications(ref);
    final trainer = switch (ref.watch(authControllerProvider)) {
      Authenticated(:final session) => session.activeRole == AppRole.trainer,
      _ => false,
    };
    return PageHeader(
      title: title,
      actions: [
        ...actions,
        HeaderIconButton(
          icon: Icons.notifications_none,
          tooltip: l10n.notificationsOpen,
          semanticLabel: unread > 0
              ? '${l10n.notificationsOpen}, ${l10n.notificationsUnread(unread)}'
              : null,
          badge: unread,
          onPressed: () => context.push(
            trainer ? trainerNotificationsPath : clientNotificationsPath,
          ),
        ),
      ],
    );
  }
}
