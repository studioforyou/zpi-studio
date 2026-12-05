import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/trainings/data/trainee_card_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainee_profile_history_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// The change history of a trainee's profile: personal details, the card's
/// goals and experience, and health notes (only with access to health data).
/// Changes made since the trainer's last visit carry an orange bar.
class TraineeProfileHistoryScreen extends ConsumerStatefulWidget {
  const TraineeProfileHistoryScreen({
    required this.query,
    required this.traineeName,
    this.onShowCard,
    super.key,
  });

  final TraineeOverviewQuery query;
  final String traineeName;

  /// Opens the trainee's card; "Zobacz w karcie" is hidden when null.
  final VoidCallback? onShowCard;

  @override
  ConsumerState<TraineeProfileHistoryScreen> createState() =>
      _TraineeProfileHistoryScreenState();
}

class _TraineeProfileHistoryScreenState
    extends ConsumerState<TraineeProfileHistoryScreen> {
  ProfileHistoryGroup? _group;

  /// The newest change seen before this visit; newer ones are new.
  int? _seenBefore;
  bool _seenRead = false;

  @override
  void initState() {
    super.initState();
    // Opening the history marks every change on it as seen.
    ref.listenManual(traineeProfileHistoryProvider(widget.query), (_, next) {
      final newest = next.value?.entries.firstOrNull;
      if (newest == null) return;
      Future.microtask(() async {
        if (!mounted) return;
        final seen = ref.read(
          profileHistorySeenProvider(widget.query).notifier,
        );
        if (!_seenRead) {
          final before = await ref.read(
            profileHistorySeenProvider(widget.query).future,
          );
          if (!mounted) return;
          setState(() {
            _seenRead = true;
            _seenBefore = before;
          });
        }
        await seen.markSeen(newest.id);
      });
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final provider = traineeProfileHistoryProvider(widget.query);

    Future<void> refresh() async {
      ref.invalidate(provider);
      try {
        await ref.read(provider.future);
      } catch (_) {
        // The failure is rendered below with a retry action.
      }
    }

    return EarlierLayouts.off(
      child: Scaffold(
        backgroundColor: ct.colors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubPageHeader(
              backLabel: widget.traineeName,
              title: l10n.traineeHistoryTitle,
            ),
            Expanded(
              child: ref
                  .watch(provider)
                  .when(
                    skipLoadingOnRefresh: true,
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => ClientErrorState(
                      text: error is ApiException && error.statusCode == 404
                          ? l10n.traineeProfileUnavailable
                          : l10n.traineeHistoryLoadError,
                      retryLabel: l10n.traineesRetry,
                      onRetry: refresh,
                    ),
                    data: (history) => RefreshIndicator(
                      onRefresh: refresh,
                      child: _content(context, l10n, history),
                    ),
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    AppLocalizations l10n,
    ProfileHistory history,
  ) {
    final ct = context.ct;
    final sp = ct.spacing;
    final health = history.healthAccess == HealthAccess.granted;
    final group = !health && _group == ProfileHistoryGroup.health
        ? null
        : _group;
    final entries = [
      for (final entry in history.entries)
        if (group == null || entry.group == group) entry,
    ];
    final days = <DateTime, List<ProfileHistoryEntry>>{};
    for (final entry in entries) {
      final at = entry.occurredAt;
      days
          .putIfAbsent(DateTime(at.year, at.month, at.day), () => [])
          .add(entry);
    }
    final seenBefore = _seenBefore;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: sp.section),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.fromLTRB(sp.page, sp.m, sp.page, sp.s),
          child: Row(
            spacing: sp.s,
            children: [
              _chip(l10n.traineeHistoryAll, null, group),
              _chip(
                l10n.traineeHistoryPersonal,
                ProfileHistoryGroup.personal,
                group,
              ),
              _chip(l10n.traineeHistoryCard, ProfileHistoryGroup.card, group),
              if (health)
                _chip(
                  l10n.traineeHistoryHealth,
                  ProfileHistoryGroup.health,
                  group,
                ),
            ],
          ),
        ),
        if (!health)
          Padding(
            padding: EdgeInsets.fromLTRB(sp.page, sp.xs, sp.page, 0),
            child: _Hint(
              history.healthAccess == HealthAccess.notShared
                  ? l10n.traineeHistoryHealthNotShared
                  : l10n.traineeHistoryHealthNoPermission,
            ),
          ),
        if (history.entries.isEmpty)
          _Empty(
            title: l10n.traineeHistoryEmptyTitle,
            text: l10n.traineeHistoryEmpty,
          )
        else if (entries.isEmpty)
          Padding(
            padding: EdgeInsets.all(sp.section),
            child: Text(
              l10n.traineeHistoryFilterEmpty,
              textAlign: TextAlign.center,
              style: ct.text.meta,
            ),
          )
        else
          for (final day in days.entries) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(sp.page, sp.xl, sp.page, sp.s),
              child: Text(
                ct.text.upper(DateFormat('dd.MM.y', 'pl').format(day.key)),
                style: ct.text.label,
              ),
            ),
            for (final (index, entry) in day.value.indexed)
              _EntryTile(
                entry: entry,
                isNew: seenBefore != null && entry.id > seenBefore,
                last: index == day.value.length - 1,
                onShowCard: widget.onShowCard,
              ),
          ],
        if (history.entries.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(sp.page, sp.xl, sp.page, 0),
            child: Text(
              history.hasMore
                  ? l10n.traineeHistoryMore(TraineeProfileHistoryApi.maxEntries)
                  : l10n.traineeHistorySince,
              style: ct.text.meta,
            ),
          ),
      ],
    );
  }

  /// An outlined filter; the selected one has an ink frame and bold text.
  Widget _chip(
    String label,
    ProfileHistoryGroup? value,
    ProfileHistoryGroup? selected,
  ) {
    final ct = context.ct;
    final c = ct.colors;
    final on = value == selected;
    return Semantics(
      selected: on,
      button: true,
      child: InkWell(
        key: Key('historyFilter-${value?.code ?? 'ALL'}'),
        onTap: () => setState(() => _group = value),
        child: Container(
          constraints: BoxConstraints(minHeight: ct.sizes.segmentHeight),
          padding: EdgeInsets.symmetric(horizontal: ct.spacing.m),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(
              color: on ? c.ink : c.line,
              width: ct.shape.hairline,
            ),
          ),
          child: Text(
            label,
            style: ct.text.segment.copyWith(
              color: on ? c.ink : c.muted,
              fontWeight: on ? ct.text.selectedWeight : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.entry,
    required this.isNew,
    required this.last,
    required this.onShowCard,
  });

  final ProfileHistoryEntry entry;

  /// Made since the trainer's last visit.
  final bool isNew;
  final bool last;
  final VoidCallback? onShowCard;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    return Container(
      key: Key('historyEntry-${entry.id}'),
      padding: EdgeInsets.symmetric(horizontal: sp.page, vertical: sp.m),
      decoration: BoxDecoration(
        border: Border(
          top: ct.hairline,
          bottom: last ? ct.hairline : BorderSide.none,
        ),
      ),
      foregroundDecoration: isNew
          ? BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: ct.colors.orange,
                  width: ct.sizes.newEntryBar,
                ),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _title(l10n, entry),
            style: ct.text.rowTitle.copyWith(
              fontWeight: ct.text.selectedWeight,
            ),
          ),
          SizedBox(height: sp.xxs),
          Text(_byline(l10n, entry), style: ct.text.meta),
          ..._details(context, l10n),
          if (onShowCard != null &&
              (entry.group == ProfileHistoryGroup.card ||
                  entry.action == 'HEALTH_NOTE_ADDED'))
            InkWell(
              key: Key('historyShowCard-${entry.id}'),
              onTap: onShowCard,
              child: Padding(
                padding: EdgeInsets.only(top: sp.s),
                child: Text(
                  l10n.traineeHistoryShowCard,
                  style: ct.text.body.copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor: ct.colors.ink,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _details(BuildContext context, AppLocalizations l10n) {
    switch (entry.group) {
      case ProfileHistoryGroup.health:
        final kind = entry.healthNoteKind;
        return [
          _FieldChange(
            label: null,
            value: [
              if (kind != null) healthKindLabel(l10n, kind),
              if (entry.action == 'HEALTH_NOTE_ARCHIVED')
                l10n.traineeHistoryHealthArchivedNote,
            ].join(' · '),
            previous: null,
          ),
        ];
      case ProfileHistoryGroup.card:
        return [
          for (final change in entry.changes)
            _FieldChange(
              label: entry.changes.length > 1
                  ? _fieldLabel(l10n, change.field)
                  : null,
              value: change.newValue ?? l10n.traineeHistoryTextCleared,
              muted: change.newValue == null,
              previous: change.oldValue == null
                  ? l10n.traineeHistoryPreviousEmpty
                  : l10n.traineeHistoryPrevious(change.oldValue!),
            ),
        ];
      case ProfileHistoryGroup.personal:
        return [
          for (final change in entry.changes)
            _FieldChange(
              label: _fieldLabel(l10n, change.field),
              value:
                  _value(change.field, change.newValue) ??
                  l10n.traineeHistoryCleared,
              muted: change.newValue == null,
              previous: switch (_value(change.field, change.oldValue)) {
                final old? => l10n.traineeHistoryPrevious(old),
                null => l10n.traineeHistoryPreviousEmpty,
              },
            ),
        ];
    }
  }

  static String? _value(String field, String? value) {
    if (value == null || field != 'birthDate') return value;
    final date = DateTime.tryParse(value);
    return date == null ? value : DateFormat('dd.MM.y', 'pl').format(date);
  }

  static bool _onlyEmergency(ProfileHistoryEntry entry) => entry.changes.every(
    (change) =>
        change.field == 'emergencyContactName' ||
        change.field == 'emergencyPhone',
  );

  static String _title(AppLocalizations l10n, ProfileHistoryEntry entry) {
    final fields = {for (final change in entry.changes) change.field};
    return switch (entry.group) {
      ProfileHistoryGroup.health =>
        entry.action == 'HEALTH_NOTE_ARCHIVED'
            ? l10n.traineeHistoryHealthArchived
            : l10n.traineeHistoryHealthAdded,
      ProfileHistoryGroup.card =>
        fields.length > 1
            ? l10n.traineeHistoryCardChanged
            : fields.contains('sportExperience')
            ? l10n.traineeHistoryExperienceChanged
            : l10n.traineeHistoryGoalsChanged,
      ProfileHistoryGroup.personal =>
        _onlyEmergency(entry)
            ? l10n.traineeHistoryEmergencyChanged
            : fields.length == 1 && fields.contains('phone')
            ? l10n.traineeHistoryContactChanged
            : l10n.traineeHistoryPersonalChanged,
    };
  }

  static String _fieldLabel(AppLocalizations l10n, String field) =>
      switch (field) {
        'firstName' => l10n.traineeHistoryFieldFirstName,
        'lastName' => l10n.traineeHistoryFieldLastName,
        'birthDate' => l10n.traineeHistoryFieldBirthDate,
        'phone' => l10n.traineeHistoryFieldPhone,
        'emergencyContactName' => l10n.traineeHistoryFieldEmergencyName,
        'emergencyPhone' => l10n.traineeHistoryFieldEmergencyPhone,
        'goals' => l10n.traineeCardGoals,
        'sportExperience' => l10n.traineeCardExperience,
        _ => field,
      };

  static String _byline(AppLocalizations l10n, ProfileHistoryEntry entry) {
    final time = DateFormat('HH:mm', 'pl').format(entry.occurredAt);
    final role = entry.actorRole;
    if (role == null) return l10n.traineeHistoryBySystem(time);
    return l10n.traineeHistoryBy(
      time,
      entry.actorName ?? l10n.traineeProfileMissing,
      roleLabel(l10n, role),
    );
  }
}

/// A changed field: a small label, the new value and, muted, what it was.
class _FieldChange extends StatelessWidget {
  const _FieldChange({
    required this.label,
    required this.value,
    required this.previous,
    this.muted = false,
  });

  final String? label;
  final String value;
  final String? previous;

  /// The value was removed.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.only(top: ct.spacing.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) Text(label!, style: ct.text.caption),
          Text(
            value,
            style: muted
                ? ct.text.body.copyWith(color: ct.colors.muted)
                : ct.text.body,
          ),
          if (previous != null) Text(previous!, style: ct.text.meta),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ct.spacing.s,
      children: [
        Icon(Icons.lock_outline, size: ct.sizes.icon, color: ct.colors.muted),
        Expanded(child: Text(text, style: ct.text.meta)),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final sp = ct.spacing;
    return Padding(
      padding: EdgeInsets.fromLTRB(sp.page, sp.section * 2, sp.page, 0),
      child: Column(
        spacing: sp.s,
        children: [
          Icon(Icons.history, size: ct.sizes.emptyIcon, color: ct.colors.faint),
          Text(title, style: ct.text.rowTitle),
          Text(text, textAlign: TextAlign.center, style: ct.text.meta),
        ],
      ),
    );
  }
}

/// Polish label of a health note kind, as on the card.
String healthKindLabel(AppLocalizations l10n, HealthNoteKind kind) =>
    switch (kind) {
      HealthNoteKind.injury => l10n.traineeCardHealthKindInjury,
      HealthNoteKind.condition => l10n.traineeCardHealthKindCondition,
      HealthNoteKind.contraindication =>
        l10n.traineeCardHealthKindContraindication,
      HealthNoteKind.other => l10n.traineeCardHealthKindOther,
    };

/// Who the author of a change is to the trainee, in lowercase.
String roleLabel(AppLocalizations l10n, ProfileHistoryRole role) =>
    switch (role) {
      ProfileHistoryRole.client => l10n.traineeHistoryRoleClient,
      ProfileHistoryRole.guardian => l10n.traineeHistoryRoleGuardian,
      ProfileHistoryRole.trainer => l10n.traineeHistoryRoleTrainer,
      ProfileHistoryRole.admin => l10n.traineeHistoryRoleAdmin,
    };
