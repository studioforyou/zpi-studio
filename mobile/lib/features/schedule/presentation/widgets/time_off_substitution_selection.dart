import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/features/schedule/data/time_off_api.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// The own classes of a time-off period, as the checklist of those to find a
/// substitute for.

class TimeOffSubstitutionSelection extends ConsumerStatefulWidget {
  const TimeOffSubstitutionSelection({
    super.key,
    required this.accountId,
    required this.from,
    required this.to,
    this.timeOffId,
    required this.enabled,
    required this.onChanged,
  });
  final String accountId;
  final DateTime from, to;
  final String? timeOffId;
  final bool enabled;
  final void Function(List<String>? ids, int? version) onChanged;
  @override
  ConsumerState<TimeOffSubstitutionSelection> createState() =>
      _SelectionState();
}

class _SelectionState extends ConsumerState<TimeOffSubstitutionSelection> {
  final _choices = <String, bool>{};
  TimeOffSubstitutionPlan? _lastPlan;
  TimeOffOptionsQuery get _query => (
    accountId: widget.accountId,
    from: widget.from,
    to: widget.to,
    timeOffId: widget.timeOffId,
  );

  @override
  void didUpdateWidget(covariant TimeOffSubstitutionSelection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId != widget.accountId ||
        oldWidget.timeOffId != widget.timeOffId) {
      _choices.clear();
    }
    if (oldWidget.from != widget.from ||
        oldWidget.to != widget.to ||
        oldWidget.accountId != widget.accountId) {
      _lastPlan = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(null, null);
      });
    }
  }

  List<String> _selected(TimeOffSubstitutionPlan plan) => [
    for (final item in plan.items)
      if (item.selectable && (_choices[item.eventId] ?? item.selected))
        item.eventId,
  ];

  void _change(TimeOffSubstitutionPlan plan, String? id, bool value) {
    setState(() {
      for (final item in plan.items) {
        if (item.selectable && (id == null || item.eventId == id)) {
          _choices[item.eventId] = value;
        }
      }
    });
    widget.onChanged(_selected(plan), plan.version);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final warning = ct.text.meta.copyWith(color: ct.colors.orangeText);
    final data = ref.watch(timeOffSubstitutionOptionsProvider(_query));
    final plan = data.isLoading || data.hasError ? null : data.asData?.value;
    if (plan == null && _lastPlan != null) {
      _lastPlan = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(null, null);
      });
    }
    if (plan != null && !identical(plan, _lastPlan)) {
      _lastPlan = plan;
      final query = _query;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _query == query) {
          widget.onChanged(_selected(plan), plan.version);
        }
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(l.timeOffCoverTitle, style: ct.text.fieldLabelAbove),
            ),
            if (plan != null)
              Text(
                '${_selected(plan).length}/${plan.items.where((i) => i.selectable).length}',
                style: ct.text.meta,
              ),
            HeaderIconButton(
              icon: Icons.info_outline,
              tooltip: l.timeOffCoverTitle,
              onPressed: () => showAppSheet<void>(
                context,
                builder: (context) => AppSheet(
                  title: l.timeOffCoverTitle,
                  titleSmall: true,
                  children: [
                    SizedBox(height: sp.m),
                    Text(l.timeOffCoverInfo, style: ct.text.body),
                  ],
                ),
              ),
            ),
          ],
        ),
        data.when(
          skipLoadingOnRefresh: false,
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.timeOffCoverError, style: warning),
              AppButton.ghost(
                label: l.scheduleRetryButton,
                icon: Icons.refresh,
                onPressed: () =>
                    ref.invalidate(timeOffSubstitutionOptionsProvider(_query)),
              ),
            ],
          ),
          data: (plan) {
            final items = plan.items
                .where(
                  (i) =>
                      i.selectable ||
                      [
                        'OPEN',
                        'CLAIMED',
                        'APPROVED',
                        'MANUAL',
                      ].contains(i.status),
                )
                .toList();
            if (items.isEmpty) {
              return Text(l.timeOffCoverEmpty, style: ct.text.meta);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (items.any(
                  (i) =>
                      i.status == 'MANUAL' ||
                      (i.selectable && !_selected(plan).contains(i.eventId)),
                ))
                  Text(l.timeOffCoverManualWarning, style: warning),
                Wrap(
                  spacing: sp.s,
                  children: [
                    AppButton.ghost(
                      label: l.timeOffCoverAll,
                      onPressed: widget.enabled
                          ? () => _change(plan, null, true)
                          : null,
                    ),
                    AppButton.ghost(
                      label: l.timeOffCoverNone,
                      onPressed: widget.enabled
                          ? () => _change(plan, null, false)
                          : null,
                    ),
                  ],
                ),
                DecoratedBox(
                  decoration: BoxDecoration(border: Border(top: ct.hairline)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final item in items)
                        AppCheckRow(
                          key: Key('time-off-cover-${item.eventId}'),
                          horizontalPadding: 0,
                          value:
                              item.selectable &&
                              (_choices[item.eventId] ?? item.selected),
                          onChanged: widget.enabled && item.selectable
                              ? (v) => _change(plan, item.eventId, v)
                              : null,
                          title: _when(item),
                          hint:
                              '${item.title} · ${item.rooms}${item.selectable ? '' : '\n${item.status == 'MANUAL' ? l.timeOffCoverManual : l.timeOffCoverAlready}'}',
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

String _when(TimeOffLesson item) =>
    '${DateFormat('EEE, d.MM', 'pl').format(item.startsAt)} · ${DateFormat('HH:mm').format(item.startsAt)}–${DateFormat('HH:mm').format(item.endsAt)}';

class TimeOffSubstitutionSummary extends ConsumerWidget {
  const TimeOffSubstitutionSummary({super.key, required this.timeOffId});
  final String timeOffId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth is! Authenticated) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final query = (accountId: auth.session.accountId, id: timeOffId);
    final data = ref.watch(timeOffSubstitutionPlanProvider(query));
    return data.when(
      loading: () => Padding(
        padding: EdgeInsets.only(top: sp.l),
        child: const LinearProgressIndicator(),
      ),
      error: (_, _) => Padding(
        padding: EdgeInsets.only(top: sp.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.timeOffCoverError,
              style: ct.text.meta.copyWith(color: ct.colors.orangeText),
            ),
            AppButton.ghost(
              label: l.scheduleRetryButton,
              icon: Icons.refresh,
              onPressed: () =>
                  ref.invalidate(timeOffSubstitutionPlanProvider(query)),
            ),
          ],
        ),
      ),
      data: (plan) {
        final items = plan.items
            .where(
              (i) =>
                  i.selected ||
                  ['OPEN', 'CLAIMED', 'APPROVED', 'MANUAL'].contains(i.status),
            )
            .toList();
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: sp.section),
            Padding(
              padding: EdgeInsets.only(bottom: sp.s),
              child: Text(
                '${l.timeOffCoverTitle} (${items.length})',
                style: ct.text.fieldLabelAbove,
              ),
            ),
            for (final item in items)
              Container(
                padding: EdgeInsets.symmetric(vertical: sp.s + sp.xxs),
                decoration: BoxDecoration(border: Border(top: ct.hairline)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_when(item), style: ct.text.rowTitle),
                          Text(item.title, style: ct.text.meta),
                        ],
                      ),
                    ),
                    SizedBox(width: sp.m),
                    Flexible(
                      child: Text(
                        switch (item.status) {
                          'OPEN' => l.timeOffCoverOpen,
                          'CLAIMED' => l.timeOffCoverClaimed,
                          'APPROVED' => l.timeOffCoverDone,
                          'CLOSED' => l.timeOffCoverClosed,
                          'MANUAL' => l.timeOffCoverManual,
                          _ => l.timeOffCoverWaiting,
                        },
                        textAlign: TextAlign.right,
                        style: ct.text.caption,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
