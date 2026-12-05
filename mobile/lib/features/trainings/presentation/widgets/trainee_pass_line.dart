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
