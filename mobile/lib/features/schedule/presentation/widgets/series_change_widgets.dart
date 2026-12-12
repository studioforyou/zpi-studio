import 'package:flutter/material.dart';
import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

/// Colours of a one-off change of a series occurrence. Orange, because red
/// already marks a cancelled event.
abstract final class ChangeColors {
  static const container = Color(0xFFFFDCBE);
  static const onContainer = Color(0xFF2C1600);
  static const accent = Color(0xFF8A5100);
  static const card = Color(0xFFFFF1E6);
  static const border = Color(0xFFFFB877);
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Whether a moved occurrence takes place on another day than usual.
bool changeMovedToAnotherDay(SeriesChange change, DateTime startsAt) =>
    change.usualStartsAt != null && !_sameDay(change.usualStartsAt!, startsAt);

/// A short name of what changed, e.g. "Zmiana godziny i sali", or
/// "Zastępstwo" when only someone else leads the event.
String changeLabel(
  AppLocalizations l10n,
  SeriesChange change,
  DateTime startsAt,
) {
  final parts = [
    if (change.moved)
      changeMovedToAnotherDay(change, startsAt)
          ? l10n.changePartDate
          : l10n.changePartTime,
    if (change.usualRooms != null) l10n.changePartRoom,
    if (change.usualInstructors != null) l10n.changePartInstructor,
  ];
  if (parts.length == 1 && change.usualInstructors != null) {
    return l10n.changeSubstitution;
  }
  final joined = parts.length == 1
      ? parts.single
      : '${parts.sublist(0, parts.length - 1).join(', ')} '
            '${l10n.changeAnd} ${parts.last}';
  return l10n.changeLabel(joined);
}
