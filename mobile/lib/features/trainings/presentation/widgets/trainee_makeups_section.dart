import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/features/trainings/data/trainee_makeups_api.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_overview_widgets.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_pass_line.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

String makeupReason(AppLocalizations l10n, MakeupReason reason) =>
    switch (reason) {
      MakeupReason.cancelledByStudio => l10n.traineeMakeupsReasonStudio,
      MakeupReason.cancelledInTime => l10n.traineeMakeupsReasonInTime,
      MakeupReason.disputeUpheld => l10n.traineeMakeupsReasonDispute,
      MakeupReason.other => l10n.traineeMakeupsReasonOther,
    };

/// "Za zajęcia Calisthenics odwołane przez studio 12.11. Można je odrobić do
/// 31.12.2026 (38 dni)." (#281): one credit in a sentence.
String traineeMakeupSentence(
  AppLocalizations l10n,
  MakeupCredit credit,
  DateTime today,
) {
  final origin = credit.origin;
  final String why;
  if (origin == null) {
    why = l10n.traineeMakeupGranted;
  } else {
    final classes = switch (origin.title) {
      final title? => l10n.traineeMakeupClassesNamed(title),
      null => l10n.traineeMakeupClasses,
    };
    final date = DateFormat('d.MM').format(origin.startsAt);
    why = switch (origin.reason) {
      MakeupReason.cancelledByStudio => l10n.traineeMakeupForStudio(
        classes,
        date,
      ),
      MakeupReason.cancelledInTime => l10n.traineeMakeupForInTime(
        classes,
        date,
      ),
      MakeupReason.disputeUpheld => l10n.traineeMakeupForDispute(classes, date),
      MakeupReason.other => l10n.traineeMakeupForOther(classes, date),
    };
  }
  final until = l10n.traineeMakeupCanUntil(
    traineeDayWithDays(l10n, credit.expiresAt, today),
  );
  return '$why $until';
}

/// "ODRABIANIE ZAJĘĆ" on the Pakiety tab (#281): how many classes the
/// trainee can make up and a sentence for each credit, which opens its
/// details. Nothing while there are none. Read-only.
class TraineeMakeupsBlock extends ConsumerWidget {
  const TraineeMakeupsBlock({required this.query, super.key});
  final TraineeOverviewQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final result = ref.watch(traineeMakeupsProvider(query));
    if (result.hasError && !result.hasValue) {
      return InfoStrip(
        key: const Key('traineeMakeupsError'),
        text: l10n.traineeMakeupsLoadError,
        actionLabel: l10n.traineeMakeupsRetry,
        onAction: () => ref.invalidate(traineeMakeupsProvider(query)),
      );
    }
    final makeups = result.value;
    if (makeups == null || makeups.items.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      key: const Key('traineeMakeups'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(l10n.traineeMakeupsSection),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: sp.page),
          child: Text(
            l10n.traineeMakeupsToDo(makeups.items.length),
            style: ct.text.rowTitle,
          ),
        ),
        for (final credit in makeups.items)
          InkWell(
            key: Key('traineeMakeup-${credit.id}'),
            onTap: () => showTraineeMakeup(context, credit, makeups),
            child: Padding(
              padding: EdgeInsets.fromLTRB(sp.page, sp.xs, sp.page, sp.xs),
              child: Text(
                traineeMakeupSentence(l10n, credit, makeups.checkedOn),
                style: ct.text.body.copyWith(color: ct.colors.muted),
              ),
            ),
          ),
        for (final limit in makeups.limits.where((limit) => limit.reached))
          Padding(
            padding: EdgeInsets.fromLTRB(sp.page, sp.xs, sp.page, 0),
            child: Text(
              l10n.traineeMakeupsLimitReached(
                limit.productName,
                limit.granted,
                limit.max,
              ),
              style: ct.text.meta,
            ),
          ),
      ],
    );
  }
}

void showTraineeMakeup(
  BuildContext context,
  MakeupCredit credit,
  TraineeMakeups makeups,
) {
  final limit = makeups.limitFor(credit.sourcePassId);
  showAppSheet<void>(
    context,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      final ct = context.ct;
      final c = ct.colors;
      final sp = ct.spacing;
      final origin = credit.origin;
      Widget value(String text) => Text(text, style: ct.text.body);
      return EarlierLayouts.off(
        child: AppSheet(
          title: l10n.traineeMakeupsDetailsTitle,
          children: [
            SheetKeyValues(
              entries: [
                (
                  l10n.traineeMakeupsValidUntil,
                  value(
                    '${traineeDate(credit.expiresAt)}, ${DateFormat('HH:mm').format(credit.expiresAt)}',
                  ),
                ),
                SheetKeyValues.text(
                  l10n.traineeMakeupsPass,
                  credit.productName,
                ),
                if (origin != null) ...[
                  SheetKeyValues.text(
                    l10n.traineeMakeupsOrigin,
                    '${origin.title ?? l10n.traineeMakeupsUnknownClass}, '
                    '${traineeDate(origin.startsAt)} ${DateFormat('HH:mm').format(origin.startsAt)}',
                  ),
                  SheetKeyValues.text(
                    l10n.traineeMakeupsReason,
                    makeupReason(l10n, origin.reason),
                  ),
                ] else
                  SheetKeyValues.text(
                    l10n.traineeMakeupsOrigin,
                    l10n.traineeMakeupsGrantedByStudio,
                  ),
                SheetKeyValues.text(
                  l10n.traineeMakeupsGrantedAt,
                  traineeDate(credit.grantedAt),
                ),
                SheetKeyValues.text(
                  l10n.traineeMakeupsPolicy,
                  credit.policyName ?? l10n.traineeMakeupsNoPolicy,
                ),
                (
                  l10n.traineeMakeupsServices,
                  credit.services.isEmpty
                      ? value(l10n.traineeMakeupsNoServices)
                      : Wrap(
                          spacing: sp.s,
                          runSpacing: sp.s,
                          children: [
                            for (final service in credit.services)
                              Container(
                                key: Key('makeupService-${service.id}'),
                                padding: EdgeInsets.symmetric(
                                  horizontal: sp.s,
                                  vertical: sp.xxs,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: c.line,
                                    width: ct.shape.hairline,
                                  ),
                                ),
                                child: Text(service.name, style: ct.text.meta),
                              ),
                          ],
                        ),
                ),
              ],
            ),
            if (limit != null)
              Padding(
                padding: EdgeInsets.only(top: sp.m),
                child: Text(
                  l10n.traineeMakeupsPassLimit(limit.granted, limit.max),
                  style: ct.text.meta,
                ),
              ),
            SheetHint(l10n.traineeMakeupsReadOnly),
          ],
        ),
      );
    },
  );
}
