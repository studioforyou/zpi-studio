import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/app/shell/client_shell.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// The Podopieczni tab: the trainees the trainer works with, and "+" to add
/// one (#281).
class TraineesScreen extends ConsumerWidget {
  const TraineesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final canCreate = canCreateClientAccounts(
      ref.watch(authControllerProvider),
    );
    return Scaffold(
      backgroundColor: context.ct.colors.background,
      appBar: ClientTabHeader(
        title: l10n.navTrainees,
        actions: [
          HeaderIconButton(
            key: const Key('addTrainee'),
            icon: Icons.add,
            tooltip: l10n.traineesAddTitle,
            onPressed: () async {
              await showAddTraineeSheet(context, canCreateAccounts: canCreate);
              if (!context.mounted) return;
              ref.invalidate(ownTraineesProvider);
              ref.invalidate(traineeOverviewsProvider);
            },
          ),
        ],
      ),
      body: const TraineesTab(),
    );
  }
}
