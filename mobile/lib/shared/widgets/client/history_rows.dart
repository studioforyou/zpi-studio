import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile/app/theme/client/client_theme.dart';
import 'package:mobile/shared/widgets/client/status.dart';

/// Four numbers in hairline cells under the month of a history (Historia
/// treningów, a trainee's Historia).
class HistorySummaryBar extends StatelessWidget {
  const HistorySummaryBar({
    super.key,
    required this.cells,
    this.semanticsLabel,
  });

  /// The value and its label, left to right.
  final List<(String, String)> cells;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    Widget cell(String value, String label, {bool last = false}) => Expanded(
      child: Container(
        padding: EdgeInsets.fromLTRB(
          ct.spacing.page,
          ct.spacing.m,
          ct.spacing.xs,
          ct.spacing.m,
        ),
        decoration: BoxDecoration(
          border: last ? null : Border(right: ct.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: ct.text.statNumber),
            SizedBox(height: ct.spacing.xs),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ct.text.caption,
            ),
          ],
        ),
      ),
    );
    return Semantics(
      label: semanticsLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: ct.hairline, bottom: ct.hairline),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (value, label)) in cells.indexed)
                cell(value, label, last: i == cells.length - 1),
            ],
          ),
        ),
      ),
    );
  }
}

/// A line under the title of a [HistoryRow]; a warning one is orange.
typedef HistoryLine = ({String text, bool warning});

/// One training of a history: the date on the left, what it was in the
/// middle and how it ended on the right.
class HistoryRow extends StatelessWidget {
  const HistoryRow({
    super.key,
    required this.startsAt,
    required this.title,
    required this.lines,
    required this.status,
    required this.tone,
    this.titleMuted = false,
    this.onTap,
    this.when,
  });

  final DateTime startsAt;
  final String title;

  /// A cancelled training has a muted title.
  final bool titleMuted;
  final List<HistoryLine> lines;
  final String status;
  final StatusTone tone;
  final VoidCallback? onTap;

  /// The line under the date in place of "pt. · 16:00".
  final String? when;

  static final _date = DateFormat('d.MM');
  static final _weekday = DateFormat('EEE', 'pl');
  static final _time = DateFormat('HH:mm');

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final row = Container(
      padding: EdgeInsets.fromLTRB(sp.page, sp.m, sp.page, sp.m),
      decoration: BoxDecoration(border: Border(bottom: ct.hairline)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: ct.sizes.timeColumn,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_date.format(startsAt), style: ct.text.historyDate),
                SizedBox(height: sp.xxs),
                Text(
                  when ??
                      '${_weekday.format(startsAt)} · ${_time.format(startsAt)}',
                  style: ct.text.caption,
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ct.text.rowTitle.copyWith(
                    color: titleMuted ? c.muted : c.ink,
                  ),
                ),
                SizedBox(height: sp.xxs),
                for (final line in lines)
                  Text(
                    line.text,
                    style: ct.text.meta.copyWith(
                      color: line.warning ? c.orangeText : c.muted,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: sp.s),
          Padding(
            padding: EdgeInsets.only(top: sp.xxs),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: ct.sizes.timeColumn * 1.6),
              child: StatusDot(label: status, tone: tone),
            ),
          ),
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}
