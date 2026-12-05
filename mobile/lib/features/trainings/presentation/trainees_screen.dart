import 'package:flutter/material.dart';
import 'package:mobile/app/shell/client_shell.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';

/// The Podopieczni tab: the trainees the trainer works with.
class TraineesScreen extends StatelessWidget {
  const TraineesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ClientTabHeader(title: AppLocalizations.of(context).navTrainees),
      body: const TraineesTab(),
    );
  }
}
