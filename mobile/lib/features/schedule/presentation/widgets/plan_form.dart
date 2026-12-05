import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile/features/schedule/data/class_planning_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// What an add form gives back to the Grafik (#281): the day of the new item,
/// to show it, and its event when the studio returned one.
typedef AddedItem = ({DateTime day, String? eventId});

/// The day in the form fields: "wtorek, 8 stycznia 2030".
String planFormDay(DateTime day) =>
    DateFormat('EEEE, d MMMM y', 'pl').format(day);

/// The day in a half-width field (Od, Do): "wt., 8.01.2030".
String planFormShortDay(DateTime day) =>
    DateFormat('EEE, d.MM.y', 'pl').format(day);

/// The frame of an add form (#281): the header with the way back to the
/// Grafik, the fields scrolling under it and the primary [button] at the
/// bottom. The widgets shared with the client use their client layout.
class PlanFormPage extends StatelessWidget {
  const PlanFormPage({
    super.key,
    required this.title,
    required this.body,
    this.button,
  });

  final String title;
  final Widget body;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    return EarlierLayouts.off(
      child: ClientFormTheme(
        child: Scaffold(
          backgroundColor: ct.colors.background,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SubPageHeader(backLabel: l10n.navSchedule, title: title),
              Expanded(child: body),
              if (button case final button?)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      sp.page,
                      sp.m,
                      sp.page,
                      sp.section,
                    ),
                    child: button,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The scrolling fields of a [PlanFormPage].
class PlanFormFields extends StatelessWidget {
  const PlanFormFields({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final sp = context.ct.spacing;
    return ListView(
      padding: EdgeInsets.fromLTRB(sp.page, sp.s, sp.page, sp.l),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: children,
    );
  }
}

/// The label above a field.
class PlanFormLabel extends StatelessWidget {
  const PlanFormLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.only(top: ct.spacing.l, bottom: ct.spacing.s),
      child: Text(text, style: ct.text.fieldLabelAbove),
    );
  }
}

/// A muted note under a field.
class PlanFormHint extends StatelessWidget {
  const PlanFormHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.only(top: ct.spacing.s),
      child: Text(text, style: ct.text.meta),
    );
  }
}

/// A message in orange under a field or a section (an error, a reason).
class PlanFormError extends StatelessWidget {
  const PlanFormError(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.only(top: ct.spacing.s),
      child: Text(
        text,
        style: ct.text.meta.copyWith(color: ct.colors.orangeText),
      ),
    );
  }
}

/// "Sprawdzam termin…" while the plan is checked.
class PlanCheckLoading extends StatelessWidget {
  const PlanCheckLoading({super.key});

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.only(top: ct.spacing.section),
      child: Row(
        children: [
          SizedBox.square(
            dimension: ct.sizes.icon,
            child: const CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: ct.spacing.m),
          Expanded(
            child: Text(
              AppLocalizations.of(context).addClassPreviewLoading,
              style: ct.text.meta,
            ),
          ),
        ],
      ),
    );
  }
}

/// Why the plan could not be checked, with a retry.
class PlanCheckError extends StatelessWidget {
  const PlanCheckError({super.key, required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: ct.spacing.section - ct.spacing.s),
        PlanFormError(text),
        AppButton.ghost(
          label: AppLocalizations.of(context).scheduleRetryButton,
          onPressed: onRetry,
        ),
      ],
    );
  }
}

/// "Termin jest wolny." in ink, the way Zmień termin says it.
class PlanCheckFree extends StatelessWidget {
  const PlanCheckFree(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.only(top: ct.spacing.section),
      child: Row(
        children: [
          Icon(Icons.check, color: ct.colors.ink, size: ct.sizes.icon),
          SizedBox(width: ct.spacing.s),
          Expanded(
            child: Text(
              text,
              key: const Key('planFree'),
              style: ct.text.rowTitle,
            ),
          ),
        ],
      ),
    );
  }
}

/// A problem with the plan in the list under the result.
Consequence planIssueConsequence(PlanIssue issue, AppLocalizations l10n) =>
    Consequence(
      icon: issue.blocking ? Icons.block : Icons.warning_amber_rounded,
      title: describePlanIssue(issue, l10n),
    );

/// The result of checking a class or a consultation, as Zmień termin shows
/// it: "Termin jest wolny." or an orange strip, then the problems. A date of
/// a recurring class that has a problem can be left out of the series.
class PlanCheckResult extends StatelessWidget {
  const PlanCheckResult({
    super.key,
    required this.preview,
    this.recurring = false,
    this.onToggleExcluded,
  });

  final PlanPreview preview;
  final bool recurring;

  /// Leaves a date out of the series or brings it back.
  final ValueChanged<DateTime>? onToggleExcluded;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final occurrences = preview.occurrences;
    final planned = occurrences.where((o) => !o.excluded).length;
    final blocked =
        occurrences.isEmpty ||
        preview.conflictCount > 0 ||
        occurrences.any((o) => !o.excluded && o.hasBlockingIssue);
    final withIssues = [
      for (final occurrence in occurrences)
        if (occurrence.issues.isNotEmpty || occurrence.excluded) occurrence,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (occurrences.isEmpty)
          ChangeStrip(
            key: const Key('planConflict'),
            l10n.addClassErrorNoOccurrences,
          )
        else if (blocked)
          ChangeStrip(
            key: const Key('planConflict'),
            recurring
                ? l10n.addClassConflictsSeries(preview.conflictCount)
                : l10n.addClassConflicts,
          )
        else
          PlanCheckFree(
            recurring
                ? l10n.addClassNoConflictsSeries(planned)
                : l10n.addClassNoConflicts,
          ),
        if (preview.warnings.isNotEmpty)
          ConsequenceList(
            items: [
              for (final warning in preview.warnings)
                planIssueConsequence(warning, l10n),
            ],
          ),
        if (!recurring && withIssues.isNotEmpty)
          ConsequenceList(
            items: [
              for (final occurrence in withIssues)
                for (final issue in occurrence.issues)
                  planIssueConsequence(issue, l10n),
            ],
          ),
        if (recurring)
          for (final occurrence in withIssues)
            _OccurrenceBlock(
              occurrence: occurrence,
              onToggleExcluded: onToggleExcluded,
            ),
      ],
    );
  }
}

/// One date of a series with its problems, and leaving it out or back in.
class _OccurrenceBlock extends StatelessWidget {
  const _OccurrenceBlock({
    required this.occurrence,
    required this.onToggleExcluded,
  });

  final PlannedOccurrence occurrence;
  final ValueChanged<DateTime>? onToggleExcluded;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final time = DateFormat('HH:mm');
    final day = DateFormat('EEEE, d MMMM', 'pl').format(occurrence.startsAt);
    final toggle = onToggleExcluded;
    return Container(
      key: Key('addClassOccurrence-${formatDate(occurrence.date)}'),
      margin: EdgeInsets.only(top: ct.spacing.l),
      padding: EdgeInsets.only(top: ct.spacing.m),
      decoration: BoxDecoration(border: Border(top: ct.hairline)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$day · ${time.format(occurrence.startsAt)}–'
            '${time.format(occurrence.endsAt)}',
            style: occurrence.excluded
                ? ct.text.rowTitle.copyWith(
                    color: c.muted,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: c.muted,
                  )
                : ct.text.rowTitle,
          ),
          if (occurrence.excluded)
            Text(l10n.addClassExcluded, style: ct.text.meta)
          else
            for (final issue in occurrence.issues)
              Text(
                describePlanIssue(issue, l10n),
                style: issue.blocking
                    ? ct.text.meta.copyWith(color: c.orangeText)
                    : ct.text.meta,
              ),
          if (occurrence.excluded || occurrence.hasBlockingIssue)
            AppButton.ghost(
              label: occurrence.excluded
                  ? l10n.addClassIncludeDate
                  : l10n.addClassExcludeDate,
              onPressed: toggle == null ? null : () => toggle(occurrence.date),
            ),
        ],
      ),
    );
  }
}

/// What a problem with a planned class is, in a sentence.
String describePlanIssue(PlanIssue issue, AppLocalizations l10n) {
  final time = DateFormat('HH:mm');
  final window = issue.startsAt != null && issue.endsAt != null
      ? '${time.format(issue.startsAt!)}–${time.format(issue.endsAt!)}'
      : '';
  final title = issue.eventTitle ?? '';
  return switch (issue.type) {
    IssueType.roomBusy => l10n.planIssueRoomBusy(title, window),
    IssueType.trainerBusy => l10n.planIssueTrainerBusy(title, window),
    IssueType.trainerOnLeave => l10n.planIssueTrainerOnLeave,
    IssueType.trainerLeaveRequested => l10n.planIssueLeaveRequested,
    IssueType.outsideWorkingHours => l10n.planIssueOutsideHours,
    IssueType.notQualified => l10n.planIssueNotQualified,
    IssueType.unknown => l10n.planIssueUnknown,
  };
}

/// Picks the day of a form from [firstDate] on.
Future<DateTime?> pickPlanDay(
  BuildContext context, {
  required DateTime current,
  required DateTime firstDate,
  DateTime? lastDate,
  DateTime? today,
}) => showDatePickerSheet(
  context,
  initial: current.isBefore(firstDate) ? firstDate : current,
  firstDate: firstDate,
  lastDate: lastDate,
  today: today,
);

/// The start-time field with the range it gives with [minutes].
class PlanTimeField extends StatelessWidget {
  const PlanTimeField({
    super.key,
    required this.time,
    required this.minutes,
    required this.onChanged,
  });

  final TimeOfDay time;
  final int minutes;

  /// `null` disables the field.
  final ValueChanged<TimeOfDay>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final start = DateTime(2000, 1, 1, time.hour, time.minute);
    final end = start.add(Duration(minutes: minutes));
    final changed = onChanged;
    return PickerField(
      title: formatPickerTime(time),
      subtitle: l10n.timePickerRange(
        formatPickerTime(time),
        DateFormat('HH:mm').format(end),
      ),
      onTap: changed == null
          ? null
          : () async {
              final picked = await showTimePickerSheet(
                context,
                initial: time,
                duration: Duration(minutes: minutes),
              );
              if (picked != null) changed(picked);
            },
    );
  }
}
