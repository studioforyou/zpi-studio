import 'package:intl/intl.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

/// The pass a trainee's personal trainings use: the main one, or else the
/// first that can be used.
TraineePass? traineePersonalPass(TraineeOverview trainee) =>
    trainee.primaryPass ?? trainee.passes.where((p) => p.eligible).firstOrNull;

/// "Pakiet PT · zostały 3 z 8 · do 7.12" (#281): the name, the entries left
/// (out of all of them when the server sends the total) and the last day.
/// "Brak pakietu na treningi personalne" without a pass.
String traineePassLine(AppLocalizations l10n, TraineePass? pass) {
  if (pass == null) return l10n.traineeNoPersonalPass;
  final left = pass.entriesRemaining;
  final total = pass.entriesTotal;
  final until = pass.validUntil;
  return [
    pass.productName,
    if (left != null)
      total == null
          ? l10n.traineePassLeft(left)
          : l10n.traineePassLeftOf(left, total),
    if (until != null) l10n.traineePassUntil(DateFormat('d.MM').format(until)),
  ].join(' · ');
}

/// "7.12.2026": a day on a trainee's screens.
String traineeDay(DateTime day) => DateFormat('d.MM.y').format(day);

/// Whole calendar days from [today] to [day]; negative once it has passed.
int traineeDaysUntil(DateTime day, DateTime today) => DateTime.utc(
  day.year,
  day.month,
  day.day,
).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

/// "7.12.2026 (14 dni)", "7.12.2026 (dziś)".
String traineeDayWithDays(AppLocalizations l10n, DateTime day, DateTime today) {
  final days = traineeDaysUntil(day, today);
  return l10n.traineeDateDays(traineeDay(day), days < 0 ? 0 : days);
}

/// The trainee's active passes for personal trainings, the main one first.
/// The server sends only passes that cover the trainer's personal trainings.
List<TraineePass> traineeActivePasses(TraineeOverview trainee) {
  final active = [
    for (final pass in trainee.passes)
      if (pass.status == 'ACTIVE') pass,
  ];
  return [
    ...active.where((pass) => pass.id == trainee.primaryPassId),
    ...active.where((pass) => pass.id != trainee.primaryPassId),
  ];
}

/// The trainee's expired passes for personal trainings, the last one first.
List<TraineePass> traineeExpiredPasses(TraineeOverview trainee) {
  final far = DateTime(0);
  return [
    for (final pass in trainee.passes)
      if (pass.status == 'EXPIRED') pass,
  ]..sort((a, b) => (b.validUntil ?? far).compareTo(a.validUntil ?? far));
}

/// "Pakiet PT: 3 z 8 wejść", "Pakiet PT: zostały 3 wejścia" without the
/// total, "Brak aktywnego pakietu" without one.
String traineeListPassLine(AppLocalizations l10n, TraineePass? pass) {
  if (pass == null) return l10n.traineesNoActivePass;
  final left = pass.entriesRemaining;
  final total = pass.entriesTotal;
  if (left == null) {
    return '${pass.productName}: ${l10n.passEntriesUnlimited.toLowerCase()}';
  }
  return total == null
      ? l10n.traineesPassLeft(pass.productName, left)
      : l10n.traineesPassOf(pass.productName, left, total);
}
