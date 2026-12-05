import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// A page with one button that runs [open] and keeps what it returns.
Future<List<Object?>> _pump(
  WidgetTester tester,
  Future<Object?> Function(BuildContext context) open, {
  Brightness brightness = Brightness.light,
}) async {
  final results = <Object?>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildClientTheme(brightness),
      locale: const Locale('pl'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async => results.add(await open(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

Finder _day(int day) =>
    find.descendant(of: find.byType(MonthDayCell), matching: find.text('$day'));

MonthDayCell _cell(WidgetTester tester, DateTime date) => tester
    .widgetList<MonthDayCell>(find.byType(MonthDayCell))
    .singleWhere((cell) => cell.date == date);

void main() {
  group('date picker sheet', () {
    testWidgets('opens on the month of the day and returns the tapped day', (
      tester,
    ) async {
      final results = await _pump(
        tester,
        (context) => showDatePickerSheet(
          context,
          initial: DateTime(2026, 11, 23),
          today: DateTime(2026, 11, 20),
        ),
      );
      expect(find.text('Wybierz dzień'), findsOneWidget);
      expect(find.text('Listopad 2026'), findsOneWidget);
      expect(_cell(tester, DateTime(2026, 11, 23)).selected, isTrue);

      await tester.tap(find.byTooltip('Następny miesiąc'));
      await tester.pumpAndSettle();
      expect(find.text('Grudzień 2026'), findsOneWidget);
      await tester.tap(_day(17).first);
      await tester.pumpAndSettle();

      expect(results, [DateTime(2026, 12, 17)]);
      expect(find.byType(DatePickerSheet), findsNothing);
    });

    testWidgets('days before the first date are greyed out and not tappable', (
      tester,
    ) async {
      final results = await _pump(
        tester,
        (context) => showDatePickerSheet(
          context,
          initial: DateTime(2026, 11, 23),
          firstDate: DateTime(2026, 11, 20),
          today: DateTime(2026, 11, 20),
        ),
      );
      final before = _cell(tester, DateTime(2026, 11, 19));
      expect(before.onTap, isNull);
      expect(_cell(tester, DateTime(2026, 11, 20)).onTap, isNotNull);
      final ct = ClientTheme.of(Brightness.light);
      final number = tester.widget<Text>(
        find.descendant(of: find.byWidget(before), matching: find.text('19')),
      );
      expect(number.style?.color, ct.colors.faint);

      await tester.tap(find.byWidget(before), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerSheet), findsOneWidget);

      // October is wholly before the first date.
      final previous = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.chevron_left),
      );
      expect(previous.onPressed, isNull);
      // Later months stay open.
      await tester.tap(find.byTooltip('Następny miesiąc'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Następny miesiąc'));
      await tester.pumpAndSettle();
      expect(find.text('Styczeń 2027'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('today is orange and days with an own class have a bar', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        await _pump(
          tester,
          (context) => showDatePickerSheet(
            context,
            initial: DateTime(2026, 11, 23),
            today: DateTime(2026, 11, 20),
            marks: {DateTime(2026, 11, 24): const DayMarks(own: true)},
          ),
          brightness: brightness,
        );
        final ct = ClientTheme.of(brightness);
        final today = tester.widget<Text>(
          find.descendant(
            of: find.byWidget(_cell(tester, DateTime(2026, 11, 20))),
            matching: find.text('20'),
          ),
        );
        expect(today.style?.color, ct.colors.orangeText);
        // No grey square behind today, unlike the Zajęcia calendar.
        expect(
          find.descendant(
            of: find.byWidget(_cell(tester, DateTime(2026, 11, 20))),
            matching: find.byWidgetPredicate(
              (w) => w is ColoredBox && w.color == ct.colors.todayFill,
            ),
          ),
          findsNothing,
        );
        Finder bar(DateTime date) => find.descendant(
          of: find.byWidget(_cell(tester, date)),
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.color == ct.colors.ownMarker,
          ),
        );
        expect(bar(DateTime(2026, 11, 24)), findsOneWidget);
        expect(bar(DateTime(2026, 11, 25)), findsNothing);
        expect(
          tester.getSemantics(
            find.byWidget(_cell(tester, DateTime(2026, 11, 20))),
          ),
          matchesSemantics(
            label: 'piątek 20 listopada, Dziś',
            isButton: true,
            hasSelectedState: true,
          ),
        );
        await tester.pumpWidget(const SizedBox.shrink());
      }
      semantics.dispose();
    });

    test('a picker field shows the day short', () async {
      await initializeDateFormatting('pl');
      expect(formatPickerDate(DateTime(2026, 11, 23)), 'pon 23.11');
      expect(formatPickerTime(const TimeOfDay(hour: 7, minute: 5)), '07:05');
    });
  });

  group('time picker sheet', () {
    testWidgets('rounds to the step, shows the range and confirms', (
      tester,
    ) async {
      final results = await _pump(
        tester,
        (context) => showTimePickerSheet(
          context,
          initial: const TimeOfDay(hour: 16, minute: 7),
          duration: const Duration(minutes: 60),
        ),
      );
      expect(find.text('Wybierz godzinę'), findsOneWidget);
      expect(find.text('16:05 – 17:05'), findsOneWidget);

      // One row up on the minute wheel.
      final rowHeight = ClientTheme.of(Brightness.light).pickers.wheelRowHeight;
      await tester.drag(
        find.byKey(const Key('time-picker-minutes')),
        Offset(0, -rowHeight),
      );
      await tester.pumpAndSettle();
      expect(find.text('16:10 – 17:10'), findsOneWidget);

      await tester.tap(find.text('Gotowe'));
      await tester.pumpAndSettle();
      expect(results, [const TimeOfDay(hour: 16, minute: 10)]);
    });

    testWidgets('the wheels loop and a late minute rounds to the next hour', (
      tester,
    ) async {
      final results = await _pump(
        tester,
        (context) => showTimePickerSheet(
          context,
          initial: const TimeOfDay(hour: 23, minute: 58),
          minuteStep: 15,
          duration: const Duration(minutes: 90),
        ),
      );
      expect(find.text('00:00 – 01:30'), findsOneWidget);
      final rowHeight = ClientTheme.of(Brightness.light).pickers.wheelRowHeight;
      await tester.drag(
        find.byKey(const Key('time-picker-hours')),
        Offset(0, rowHeight),
      );
      await tester.pumpAndSettle();
      expect(find.text('23:00 – 00:30'), findsOneWidget);

      await tester.tap(find.text('Gotowe'));
      await tester.pumpAndSettle();
      expect(results, [const TimeOfDay(hour: 23, minute: 0)]);
    });

    testWidgets('without a duration no range is shown; screen readers step', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        (context) => showTimePickerSheet(
          context,
          initial: const TimeOfDay(hour: 9, minute: 0),
        ),
      );
      expect(find.byKey(const Key('time-picker-range')), findsNothing);
      expect(
        tester.getSemantics(find.byKey(const Key('time-picker-hours'))),
        matchesSemantics(
          label: 'Godzina',
          value: '09',
          increasedValue: '10',
          decreasedValue: '08',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );
      semantics.dispose();
    });
  });

  group('duration stepper', () {
    Future<List<int>> pumpStepper(WidgetTester tester, int start) async {
      final changes = <int>[];
      var minutes = start;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildClientTheme(Brightness.light),
          locale: const Locale('pl'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => DurationStepper(
                minutes: minutes,
                onChanged: (value) {
                  changes.add(value);
                  setState(() => minutes = value);
                },
              ),
            ),
          ),
        ),
      );
      return changes;
    }

    testWidgets('steps by five minutes', (tester) async {
      final changes = await pumpStepper(tester, 60);
      expect(find.text('60 min'), findsOneWidget);
      await tester.tap(find.byTooltip('Dłużej o 5 min'));
      await tester.pump();
      expect(find.text('65 min'), findsOneWidget);
      await tester.tap(find.byTooltip('Krócej o 5 min'));
      await tester.pump();
      await tester.tap(find.byTooltip('Krócej o 5 min'));
      await tester.pump();
      expect(find.text('55 min'), findsOneWidget);
      expect(changes, [65, 60, 55]);
    });

    testWidgets('stops at the shortest and the longest duration', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final changes = await pumpStepper(tester, 15);
      IconButton button(String tooltip) => tester.widget<IconButton>(
        find.widgetWithIcon(
          IconButton,
          tooltip.startsWith('K') ? Icons.remove : Icons.add,
        ),
      );
      expect(button('Krócej o 5 min').onPressed, isNull);
      expect(
        tester.getSemantics(find.byType(DurationStepper)),
        matchesSemantics(
          label: 'Czas trwania',
          value: '15 min',
          increasedValue: '20 min',
          hasIncreaseAction: true,
        ),
      );

      await pumpStepper(tester, 240);
      expect(button('Dłużej o 5 min').onPressed, isNull);
      expect(changes, isEmpty);
      semantics.dispose();
    });
  });
}
