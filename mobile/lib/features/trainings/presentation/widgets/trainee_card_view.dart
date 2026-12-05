import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/features/trainings/data/trainee_card_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/trainee_card_edit_screen.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// The "Karta" tab of a trainee: goals, sport experience and the health
/// restrictions the trainee shared with the trainer.
class TraineeCardView extends ConsumerWidget {
  const TraineeCardView({required this.query, super.key});

  final TraineeOverviewQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final provider = traineeCardProvider(query);
    Future<void> refresh() async {
      ref.invalidate(provider);
      try {
        await ref.read(provider.future);
      } catch (_) {
        // The failure is rendered below with a retry action.
      }
    }

    return ref
        .watch(provider)
        .when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: false,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ClientErrorState(
            text: error is TraineeCardException && error.isUnavailable
                ? l10n.traineeCardUnavailable
                : l10n.traineeCardLoadError,
            retryLabel: l10n.traineesRetry,
            onRetry: refresh,
          ),
          data: (card) => RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: ct.spacing.section),
              children: [
                _GoalsSection(query: query, card: card),
                _HealthSection(query: query, card: card),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    ct.spacing.page,
                    ct.spacing.xl,
                    ct.spacing.page,
                    0,
                  ),
                  child: Text(l10n.traineeCardShared, style: ct.text.meta),
                ),
              ],
            ),
          ),
        );
  }
}

String _date(DateTime date) => DateFormat('d.MM.y', 'pl').format(date);

/// A section label in capitals with one text action on the right.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
    this.actionKey,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        ct.spacing.page,
        ct.spacing.l,
        ct.spacing.s,
        0,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: ct.sizes.tapTarget),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(ct.text.upper(title), style: ct.text.label),
              ),
            ),
            if (actionLabel case final label?)
              TextButton(
                key: actionKey,
                onPressed: onAction,
                child: Text(
                  label,
                  style: ct.text.buttonGhost.copyWith(
                    color: ct.colors.ink,
                    decoration: TextDecoration.underline,
                    decorationColor: ct.colors.ink,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Goals and sport experience, each under its label with "Edytuj", and who
/// changed them last.
class _GoalsSection extends ConsumerWidget {
  const _GoalsSection({required this.query, required this.card});

  final TraineeOverviewQuery query;
  final TraineeCard card;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    await Navigator.of(context).push<TraineeCard>(
      MaterialPageRoute(
        builder: (_) => TraineeCardEditScreen(query: query, card: card),
      ),
    );
    // Also after leaving without saving: the edit may have shown a newer card.
    if (context.mounted) ref.invalidate(traineeCardProvider(query));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final updated = switch ((card.updatedAt, card.updatedBy)) {
      (final at?, final name?) => l10n.traineeCardUpdated(_date(at), name),
      (final at?, null) => l10n.traineeCardUpdatedAt(_date(at)),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: l10n.traineeCardGoals,
          actionLabel: l10n.traineeCardEditAction,
          actionKey: const Key('editGoals'),
          onAction: () => _edit(context, ref),
        ),
        _Text(value: card.goals),
        _SectionHeader(
          title: l10n.traineeCardExperience,
          actionLabel: l10n.traineeCardEditAction,
          actionKey: const Key('editExperience'),
          onAction: () => _edit(context, ref),
        ),
        _Text(value: card.sportExperience),
        if (updated != null)
          Padding(
            padding: EdgeInsets.fromLTRB(sp.page, sp.s, sp.page, 0),
            child: Text(
              updated,
              key: const Key('traineeCardUpdated'),
              style: ct.text.meta,
            ),
          ),
      ],
    );
  }
}

class _Text extends StatelessWidget {
  const _Text({required this.value});

  final String? value;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: ct.spacing.page),
      child: SelectableText(
        value ?? l10n.traineeCardNotFilled,
        style: value == null
            ? ct.text.body.copyWith(color: ct.colors.muted)
            : ct.text.body,
      ),
    );
  }
}

class _HealthSection extends ConsumerStatefulWidget {
  const _HealthSection({required this.query, required this.card});

  final TraineeOverviewQuery query;
  final TraineeCard card;

  @override
  ConsumerState<_HealthSection> createState() => _HealthSectionState();
}

class _HealthSectionState extends ConsumerState<_HealthSection> {
  bool _archiveOpen = false;

  TraineeOverviewQuery get query => widget.query;

  Future<void> _add() async {
    final added = await showAppSheet<bool>(
      context,
      builder: (_) => EarlierLayouts.off(
        child: _AddHealthNoteSheet(customerId: query.customerId),
      ),
    );
    if (!mounted) return;
    ref.invalidate(traineeCardProvider(query));
    if (added == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).traineeCardHealthAdded),
        ),
      );
    }
  }

  Future<void> _archive(HealthNote note) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppSheet<bool>(
      context,
      builder: (context) => EarlierLayouts.off(
        child: AppSheet(
          title: l10n.traineeCardHealthArchiveTitle,
          titleSmall: true,
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppButton.primary(
                key: const Key('confirmArchiveHealthNote'),
                label: l10n.traineeCardHealthArchive,
                onPressed: () => Navigator.of(context).pop(true),
              ),
              AppButton.ghost(
                label: l10n.traineeCardCancel,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
          children: [SheetHint(l10n.traineeCardHealthArchiveText)],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(traineeCardApiProvider)
          .archiveHealthNote(query.customerId, note.id);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.traineeCardHealthArchiveDone)),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_healthError(l10n, e))));
    }
    if (mounted) ref.invalidate(traineeCardProvider(query));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final card = widget.card;
    final granted = card.healthAccess == HealthAccess.granted;
    final current = card.currentHealthNotes;
    final archived = card.archivedHealthNotes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: l10n.traineeCardHealth,
          actionLabel: granted ? l10n.traineeCardHealthAdd : null,
          actionKey: const Key('addHealthNote'),
          onAction: _add,
        ),
        ...switch (card.healthAccess) {
          HealthAccess.notShared => [
            _Locked(text: l10n.traineeCardHealthNotShared),
          ],
          HealthAccess.noPermission => [
            _Locked(text: l10n.traineeCardHealthNoPermission),
          ],
          HealthAccess.granted => [
            Padding(
              padding: EdgeInsets.fromLTRB(sp.page, 0, sp.page, sp.s),
              child: Text(
                l10n.traineeCardHealthConsent,
                key: const Key('traineeHealthConsent'),
                style: ct.text.meta,
              ),
            ),
            if (current.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: sp.page),
                child: Text(
                  l10n.traineeCardHealthEmpty,
                  style: ct.text.body.copyWith(color: ct.colors.muted),
                ),
              ),
            for (final note in current)
              _HealthNoteTile(note: note, onArchive: () => _archive(note)),
            if (archived.isNotEmpty) ...[
              AppRow(
                key: const Key('archivedHealthNotes'),
                title: l10n.traineeCardHealthArchivedSection(archived.length),
                trailing: Icon(
                  _archiveOpen ? Icons.expand_less : Icons.expand_more,
                  size: ct.sizes.icon,
                  color: ct.colors.muted,
                ),
                bottomLine: !_archiveOpen,
                onTap: () => setState(() => _archiveOpen = !_archiveOpen),
              ),
              if (_archiveOpen)
                for (final note in archived) _HealthNoteTile(note: note),
            ],
          ],
        },
      ],
    );
  }
}

String _healthError(AppLocalizations l10n, Object error) => switch (error) {
  TraineeCardException(isHealthAccessDenied: true) =>
    l10n.traineeCardHealthAccessLost,
  TraineeCardException(isUnavailable: true) => l10n.traineeCardUnavailable,
  _ => l10n.traineeCardHealthSaveError,
};

String _kindLabel(AppLocalizations l10n, HealthNoteKind kind) => switch (kind) {
  HealthNoteKind.injury => l10n.traineeCardHealthKindInjury,
  HealthNoteKind.condition => l10n.traineeCardHealthKindCondition,
  HealthNoteKind.contraindication => l10n.traineeCardHealthKindContraindication,
  HealthNoteKind.other => l10n.traineeCardHealthKindOther,
};

class _Locked extends StatelessWidget {
  const _Locked({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: ct.spacing.page),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ct.spacing.m,
        children: [
          Icon(Icons.lock_outline, color: ct.colors.muted, size: ct.sizes.icon),
          Expanded(
            child: Text(
              text,
              style: ct.text.body.copyWith(color: ct.colors.muted),
            ),
          ),
        ],
      ),
    );
  }
}

/// One health note: its kind, the description and who added it when; an
/// archived one muted, with who archived it.
class _HealthNoteTile extends StatelessWidget {
  const _HealthNoteTile({required this.note, this.onArchive});

  final HealthNote note;

  /// `null` for an archived note.
  final VoidCallback? onArchive;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final muted = note.isArchived;
    return Container(
      padding: EdgeInsets.fromLTRB(sp.page, sp.m, sp.s, sp.m),
      decoration: BoxDecoration(border: Border(top: ct.hairline)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: sp.xxs,
              children: [
                Text(_kindLabel(l10n, note.kind), style: ct.text.meta),
                SelectableText(
                  note.description,
                  style: muted
                      ? ct.text.body.copyWith(color: c.muted)
                      : ct.text.body,
                ),
                Text(switch (note.reportedBy) {
                  final name? => l10n.traineeCardHealthReported(
                    _date(note.reportedAt),
                    name,
                  ),
                  null => l10n.traineeCardHealthReportedAt(
                    _date(note.reportedAt),
                  ),
                }, style: ct.text.meta),
                if (note.archivedAt case final archivedAt?)
                  Text(switch (note.archivedBy) {
                    final name? => l10n.traineeCardHealthArchivedBy(
                      _date(archivedAt),
                      name,
                    ),
                    null => l10n.traineeCardHealthArchivedAt(_date(archivedAt)),
                  }, style: ct.text.meta),
              ],
            ),
          ),
          if (onArchive != null)
            IconButton(
              onPressed: onArchive,
              tooltip: l10n.traineeCardHealthArchive,
              icon: Icon(
                Icons.archive_outlined,
                size: ct.sizes.icon,
                color: c.ink,
              ),
            )
          else
            SizedBox(width: sp.s),
        ],
      ),
    );
  }
}

class _AddHealthNoteSheet extends ConsumerStatefulWidget {
  const _AddHealthNoteSheet({required this.customerId});

  final String customerId;

  @override
  ConsumerState<_AddHealthNoteSheet> createState() =>
      _AddHealthNoteSheetState();
}

class _AddHealthNoteSheetState extends ConsumerState<_AddHealthNoteSheet> {
  final _description = TextEditingController();
  HealthNoteKind _kind = HealthNoteKind.injury;
  bool _saving = false;
  bool _missingDescription = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    final description = _description.text.trim();
    if (description.isEmpty) {
      setState(() => _missingDescription = true);
      return;
    }
    setState(() {
      _saving = true;
      _missingDescription = false;
      _error = null;
    });
    try {
      await ref
          .read(traineeCardApiProvider)
          .addHealthNote(
            widget.customerId,
            kind: _kind,
            description: description,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = _healthError(l10n, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    return ClientFormTheme(
      child: AppSheet(
        title: l10n.traineeCardHealthAddTitle,
        footer: AppButton.primary(
          key: const Key('saveHealthNote'),
          label: l10n.traineeCardSave,
          loading: _saving,
          onPressed: _save,
        ),
        children: [
          Text(l10n.traineeCardHealthKind, style: ct.text.fieldLabelAbove),
          SizedBox(height: sp.s),
          ChoiceOptions<HealthNoteKind>(
            options: [
              for (final kind in HealthNoteKind.values)
                ChoiceOption(
                  value: kind,
                  title: _kindLabel(l10n, kind),
                  enabled: !_saving,
                ),
            ],
            selected: _kind,
            onChanged: (kind) => setState(() => _kind = kind),
          ),
          SizedBox(height: sp.l),
          Text(
            l10n.traineeCardHealthDescription,
            style: ct.text.fieldLabelAbove,
          ),
          SizedBox(height: sp.s),
          TextField(
            key: const Key('healthNoteDescription'),
            controller: _description,
            enabled: !_saving,
            autofocus: true,
            maxLength: healthNoteMaxLength,
            minLines: 2,
            maxLines: 5,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: ct.text.body,
            onChanged: (_) {
              if (_missingDescription) {
                setState(() => _missingDescription = false);
              }
            },
            decoration: InputDecoration(
              hintText: l10n.traineeCardHealthDescriptionHint,
              errorText: _missingDescription
                  ? l10n.traineeCardHealthDescriptionRequired
                  : null,
            ),
          ),
          SheetHint(l10n.traineeCardHealthAddInfo),
          if (_error case final error?)
            Padding(
              padding: EdgeInsets.only(top: sp.s),
              child: Text(
                error,
                style: ct.text.meta.copyWith(color: ct.colors.orangeText),
              ),
            ),
        ],
      ),
    );
  }
}
