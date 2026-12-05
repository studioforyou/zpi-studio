import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/features/trainings/data/trainee_card_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Edits the goals and sport experience on a trainee's card. Pops with the
/// saved card. The card is shared by the trainee's trainers, so a change
/// someone saved in the meantime is shown under the fields before the
/// trainer saves again.
class TraineeCardEditScreen extends ConsumerStatefulWidget {
  const TraineeCardEditScreen({
    required this.query,
    required this.card,
    super.key,
  });

  final TraineeOverviewQuery query;
  final TraineeCard card;

  @override
  ConsumerState<TraineeCardEditScreen> createState() =>
      _TraineeCardEditScreenState();
}

class _TraineeCardEditScreenState extends ConsumerState<TraineeCardEditScreen> {
  late final _goals = TextEditingController(text: widget.card.goals ?? '');
  late final _experience = TextEditingController(
    text: widget.card.sportExperience ?? '',
  );

  /// The saved card the change is based on; a newer one after a conflict.
  late TraineeCard _base = widget.card;
  bool _conflict = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _goals.dispose();
    _experience.dispose();
    super.dispose();
  }

  bool get _changed =>
      _goals.text.trim() != (_base.goals ?? '') ||
      _experience.text.trim() != (_base.sportExperience ?? '');

  Future<void> _save() async {
    if (_saving || !_changed) return;
    FocusScope.of(context).unfocus();
    final l10n = AppLocalizations.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    final api = ref.read(traineeCardApiProvider);
    try {
      final saved = await api.update(
        widget.query.customerId,
        goals: _goals.text,
        sportExperience: _experience.text,
        version: _base.version,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.traineeCardSaved)));
      Navigator.of(context).pop(saved);
    } on TraineeCardException catch (e) {
      if (e.isVersionConflict) {
        await _loadNewer(api, l10n);
      } else if (mounted) {
        setState(
          () => _error = e.isUnavailable
              ? l10n.traineeCardUnavailable
              : l10n.traineeCardSaveError,
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = l10n.traineeCardSaveError);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Takes what another trainer saved into the fields the trainer has not
  /// changed; a changed field keeps the trainer's text and shows the saved
  /// one under it. The next save is based on the newer card.
  Future<void> _loadNewer(TraineeCardApi api, AppLocalizations l10n) async {
    try {
      final newer = await api.fetch(widget.query.customerId);
      if (!mounted) return;
      setState(() {
        if (_goals.text.trim() == (_base.goals ?? '')) {
          _goals.text = newer.goals ?? '';
        }
        if (_experience.text.trim() == (_base.sportExperience ?? '')) {
          _experience.text = newer.sportExperience ?? '';
        }
        _base = newer;
        _conflict = true;
      });
    } on TraineeCardException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e.isUnavailable
            ? l10n.traineeCardUnavailable
            : l10n.traineeCardSaveError,
      );
    } catch (_) {
      if (mounted) setState(() => _error = l10n.traineeCardSaveError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    return EarlierLayouts.off(
      child: ClientFormTheme(
        child: Scaffold(
          backgroundColor: ct.colors.background,
          body: ListenableBuilder(
            listenable: Listenable.merge([_goals, _experience]),
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SubPageHeader(
                  backLabel: l10n.traineeCardTab,
                  title: l10n.traineeCardEditTitle,
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(sp.page, sp.l, sp.page, sp.l),
                    children: [
                      if (_conflict)
                        Padding(
                          padding: EdgeInsets.only(bottom: sp.l),
                          child: InfoStrip(
                            key: const Key('traineeCardConflict'),
                            text: switch (_base.updatedBy) {
                              final name? => l10n.traineeCardConflictBy(name),
                              null => l10n.traineeCardConflict,
                            },
                            topGap: false,
                            horizontalPadding: sp.m,
                          ),
                        ),
                      _field(
                        key: const Key('traineeCardGoals'),
                        controller: _goals,
                        label: l10n.traineeCardGoals,
                        hint: l10n.traineeCardGoalsHint,
                        saved: _base.goals,
                      ),
                      SizedBox(height: sp.l),
                      _field(
                        key: const Key('traineeCardExperience'),
                        controller: _experience,
                        label: l10n.traineeCardExperience,
                        hint: l10n.traineeCardExperienceHint,
                        saved: _base.sportExperience,
                      ),
                      if (_error case final error?)
                        Padding(
                          padding: EdgeInsets.only(top: sp.s),
                          child: Text(
                            error,
                            key: const Key('traineeCardError'),
                            style: ct.text.meta.copyWith(
                              color: ct.colors.orangeText,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      sp.page,
                      sp.m,
                      sp.page,
                      sp.section,
                    ),
                    child: AppButton.primary(
                      key: const Key('traineeCardSave'),
                      label: l10n.traineeCardSave,
                      loading: _saving,
                      onPressed: _saving || !_changed ? null : _save,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String label,
    required String hint,
    required String? saved,
  }) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: ct.text.fieldLabelAbove),
        SizedBox(height: ct.spacing.s),
        AppTextArea(
          key: key,
          controller: controller,
          hint: hint,
          enabled: !_saving,
          maxLength: traineeCardTextMaxLength,
        ),
        // After a conflict: what is saved now, to compare with the own text.
        if (_conflict && controller.text.trim() != (saved ?? ''))
          SelectableText(
            saved == null
                ? l10n.traineeCardConflictSavedEmpty
                : l10n.traineeCardConflictSaved(saved),
            style: ct.text.meta,
          ),
      ],
    );
  }
}
