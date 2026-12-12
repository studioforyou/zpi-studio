import 'package:mobile/features/schedule/data/schedule_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

/// The name of an event kind ("Zajęcia", "Trening personalny").
String eventKindLabel(AppLocalizations l10n, EventKind kind) => switch (kind) {
  EventKind.groupClass => l10n.eventKindClass,
  EventKind.personalTraining => l10n.eventKindPersonalTraining,
  EventKind.workshop => l10n.eventKindWorkshop,
  EventKind.consultation => l10n.eventKindConsultation,
  EventKind.block => l10n.eventKindBlock,
};
