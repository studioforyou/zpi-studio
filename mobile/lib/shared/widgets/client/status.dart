import 'package:flutter/material.dart';
import 'package:mobile/app/theme/client/client_theme.dart';
import 'package:mobile/shared/widgets/client/app_button.dart';

enum StatusTone {
  /// "Aktywny".
  ok,

  /// "Zaplanowany".
  scheduled,

  /// "Czeka na płatność", "Zawieszony".
  warning,

  /// "Wygasł", "Anulowany".
  off,
}

/// A round dot followed by a status label, both in the tone's colour.
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final color = switch (tone) {
      StatusTone.ok => c.ok,
      StatusTone.scheduled => c.scheduled,
      StatusTone.warning => c.orange,
      StatusTone.off => c.muted,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: ct.sizes.statusDot,
          height: ct.sizes.statusDot,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        SizedBox(width: ct.spacing.s - 1),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ct.text.status.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

/// A round orange count. Hidden when [count] is 0.
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final ct = context.ct;
    return ExcludeSemantics(
      child: Container(
        constraints: BoxConstraints(
          minWidth: ct.sizes.badge,
          minHeight: ct.sizes.badge,
        ),
        padding: EdgeInsets.symmetric(horizontal: ct.spacing.xxs + 1),
        alignment: Alignment.center,
        // A circle for one digit, a pill for more: the one round mark.
        decoration: BoxDecoration(
          color: ct.colors.orange,
          borderRadius: BorderRadius.circular(ct.sizes.badge / 2),
        ),
        child: Text(count > 99 ? '99+' : '$count', style: ct.text.badge),
      ),
    );
  }
}

/// [child] with a [CountBadge] on its top right corner.
class WithBadge extends StatelessWidget {
  const WithBadge({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return child;
    final ct = context.ct;
    final offset = ct.sizes.badge / 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -offset + ct.spacing.xxs,
          right: -offset,
          child: CountBadge(count: count),
        ),
      ],
    );
  }
}

/// A full-width orange-tinted strip with one line of text and an underlined
/// action on the right (make-up credits, "Zwolniło się miejsce").
class InfoStrip extends StatelessWidget {
  const InfoStrip({
    super.key,
    required this.text,
    this.detail,
    this.actionLabel,
    this.onAction,
    this.topGap = true,
    this.calm = false,
    this.horizontalPadding,
  });

  final String text;

  /// A secondary line under [text] (the reason given for a request).
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Adds the section gap above the strip.
  final bool topGap;

  /// A light teal strip in ink, for information that is not a change or a
  /// warning ("Nie odnawiasz tego karnetu").
  final bool calm;

  /// Space before the text; the page margin by default, less inside a card.
  final double? horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final foreground = calm ? c.ink : c.orangeText;
    final textStyle = ct.text.strip.copyWith(color: foreground);
    return Padding(
      padding: EdgeInsets.only(top: topGap ? sp.section : 0),
      child: Container(
        width: double.infinity,
        color: calm ? c.primarySoft : c.orangeTint,
        padding: EdgeInsets.fromLTRB(
          horizontalPadding ?? sp.page,
          sp.xs,
          sp.m,
          sp.xs,
        ),
        constraints: BoxConstraints(minHeight: ct.sizes.tapTarget),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle,
                  ),
                  if (detail case final detail?)
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ct.text.meta.copyWith(color: foreground),
                    ),
                ],
              ),
            ),
            if (actionLabel != null)
              InkWell(
                onTap: onAction,
                child: Container(
                  constraints: BoxConstraints(minHeight: ct.sizes.tapTarget),
                  padding: EdgeInsets.symmetric(horizontal: sp.xs + sp.xxs),
                  alignment: Alignment.center,
                  child: Text(
                    actionLabel!,
                    style: ct.text.buttonGhost.copyWith(
                      color: foreground,
                      decoration: TextDecoration.underline,
                      decorationColor: foreground,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A square of initials (chat and person avatars, profile).
class SquareAvatar extends StatelessWidget {
  const SquareAvatar({
    super.key,
    required this.initials,
    required this.background,
    required this.foreground,
    this.size,
    this.style,
  });

  final String initials;
  final Color background;
  final Color foreground;

  /// Defaults to [ClientSizes.avatar].
  final double? size;
  final TextStyle? style;

  /// Up to two initials of [name].
  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p.characters.first.toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final dimension = size ?? ct.sizes.avatar;
    return ExcludeSemantics(
      child: Container(
        width: dimension,
        height: dimension,
        color: background,
        alignment: Alignment.center,
        child: Text(
          initials,
          style: (style ?? ct.text.button).copyWith(color: foreground),
        ),
      ),
    );
  }
}

/// Something could not be loaded: an icon, what happened and a retry
/// button, in the middle of the space it gets. In a bounded area it scrolls,
/// so pull to refresh still works around it.
class ClientErrorState extends StatelessWidget {
  const ClientErrorState({
    super.key,
    required this.text,
    required this.retryLabel,
    required this.onRetry,
    this.icon = Icons.cloud_off_outlined,
    this.scrollable = true,
  });

  final String text;
  final String retryLabel;
  final VoidCallback onRetry;
  final IconData icon;

  /// Off inside a scroll view that already fills the space.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final content = Padding(
      padding: EdgeInsets.all(ct.spacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: ct.sizes.emptyIcon,
            color: Theme.of(context).colorScheme.primary,
          ),
          SizedBox(height: ct.spacing.m),
          Text(text, textAlign: TextAlign.center, style: ct.text.body),
          SizedBox(height: ct.spacing.l),
          AppButton(label: retryLabel, onPressed: onRetry),
        ],
      ),
    );
    if (!scrollable) return Center(child: content);
    return LayoutBuilder(
      builder: (context, box) => !box.hasBoundedHeight
          ? Center(child: content)
          : SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Center(child: content),
              ),
            ),
    );
  }
}
