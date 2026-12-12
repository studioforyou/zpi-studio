import 'package:flutter/material.dart';
import 'package:mobile/features/trainings/data/event_participants_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// A participant of the trainer's class: initials, name, a short description
/// and two square toggles, present and absent (#281).
class AttendanceRow extends StatelessWidget {
  const AttendanceRow({
    super.key,
    required this.name,
    this.description,
    required this.attendance,
    required this.onChanged,
  });

  final String name;

  /// A short line under the name ("Dziecko · 9 lat").
  final String? description;
  final Attendance attendance;

  /// `null` shows the attendance without letting it change.
  final ValueChanged<Attendance>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    return Container(
      constraints: BoxConstraints(minHeight: ct.sizes.tapTarget),
      padding: EdgeInsets.symmetric(vertical: sp.s),
      decoration: BoxDecoration(border: Border(top: ct.hairline)),
      child: Row(
        children: [
          SquareAvatar(
            initials: SquareAvatar.initialsOf(name),
            background: c.surface,
            foreground: c.muted,
            size: ct.sizes.avatarSmall,
          ),
          SizedBox(width: sp.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: ct.text.rowTitle),
                if (description != null)
                  Text(description!, style: ct.text.meta),
              ],
            ),
          ),
          SizedBox(width: sp.s),
          _Toggle(
            icon: Icons.check,
            label: l10n.attendancePresent,
            selected: attendance == Attendance.present,
            fill: c.primary,
            onFill: c.onPrimary,
            onTap: onChanged == null
                ? null
                : () => onChanged!(Attendance.present),
          ),
          SizedBox(width: sp.xs),
          _Toggle(
            icon: Icons.close,
            label: l10n.attendanceAbsent,
            selected: attendance == Attendance.absent,
            fill: c.orange,
            onFill: c.onPrimary,
            onTap: onChanged == null
                ? null
                : () => onChanged!(Attendance.absent),
          ),
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.icon,
    required this.label,
    required this.selected,
    required this.fill,
    required this.onFill,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color fill;
  final Color onFill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final enabled = onTap != null;
    final size = ct.sizes.attendanceToggle;
    final Color background;
    final Color glyph;
    final Color frame;
    if (selected) {
      background = enabled ? fill : c.line;
      glyph = enabled ? onFill : c.muted;
      frame = background;
    } else {
      background = c.background;
      glyph = enabled ? c.muted : c.faint;
      frame = enabled ? c.line : c.surface;
    }
    return Semantics(
      button: true,
      label: label,
      selected: selected,
      enabled: enabled,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            // The whole tap target answers, the square is drawn inside.
            dimension: ct.sizes.tapTarget,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: background,
                  border: Border.all(color: frame, width: ct.shape.hairline),
                ),
                child: Icon(icon, size: ct.sizes.attendanceGlyph, color: glyph),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
