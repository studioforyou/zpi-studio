import 'package:flutter/material.dart';
import 'package:mobile/app/theme/client/client_theme.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

/// "− 60 min +": a duration in minutes changed in steps, kept between a
/// shortest and a longest one. Steps and limits come from the theme config
/// unless given.
class DurationStepper extends StatelessWidget {
  const DurationStepper({
    super.key,
    required this.minutes,
    required this.onChanged,
    this.step,
    this.min,
    this.max,
  });

  final int minutes;

  /// `null` shows the duration without changing it.
  final ValueChanged<int>? onChanged;
  final int? step;
  final int? min;
  final int? max;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final p = ct.pickers;
    final step = this.step ?? p.durationStep;
    final min = this.min ?? p.durationMin;
    final max = this.max ?? p.durationMax;
    final change = onChanged;
    final shorter = change != null && minutes - step >= min
        ? () => change(minutes - step)
        : null;
    final longer = change != null && minutes + step <= max
        ? () => change(minutes + step)
        : null;

    Widget button(IconData icon, String tooltip, VoidCallback? onPressed) =>
        IconButton(
          tooltip: tooltip,
          constraints: BoxConstraints.tight(Size.square(ct.sizes.tapTarget)),
          icon: Icon(
            icon,
            size: ct.sizes.icon,
            color: onPressed == null ? c.faint : c.ink,
          ),
          onPressed: onPressed,
        );

    return Semantics(
      container: true,
      label: l10n.durationLabel,
      value: l10n.durationMinutes(minutes),
      increasedValue: longer == null
          ? null
          : l10n.durationMinutes(minutes + step),
      decreasedValue: shorter == null
          ? null
          : l10n.durationMinutes(minutes - step),
      onIncrease: longer,
      onDecrease: shorter,
      child: Container(
        decoration: BoxDecoration(border: Border.fromBorderSide(ct.hairline)),
        child: Row(
          children: [
            button(Icons.remove, l10n.durationShorter(step), shorter),
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  l10n.durationMinutes(minutes),
                  textAlign: TextAlign.center,
                  style: ct.text.nextClass,
                ),
              ),
            ),
            button(Icons.add, l10n.durationLonger(step), longer),
          ],
        ),
      ),
    );
  }
}
