/// Asking for a day, or a time of day, on a panel as every dialog is.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controls.dart';
import 'dates.dart';
import 'fields.dart';
import 'here.dart';
import 'marks.dart';
import 'motion.dart';
import 'palette.dart';
import 'panel_dialog.dart';

/// Asks for a day, from [initial]: a click on one picks it.
Future<DateTime?> askForDate(BuildContext context, DateTime initial) =>
    showAppDialog<DateTime>(
      context: context,
      builder: (context) => _DateDialog(initial: initial),
    );

/// A month as a table, its weeks from Monday (grondwet 8). The arrow keys —
/// or h j k l — go from day to day, Page Up and Down from month to month,
/// and Enter takes the day they are on.
class _DateDialog extends StatefulWidget {
  const _DateDialog({required this.initial});

  final DateTime initial;

  @override
  State<_DateDialog> createState() => _DateDialogState();
}

class _DateDialogState extends State<_DateDialog> {
  late DateTime _day = DateUtils.dateOnly(widget.initial);

  void _go(int days) =>
      setState(() => _day = DateTime(_day.year, _day.month, _day.day + days));

  /// [by] months on, to the same day, or the last of a shorter month.
  void _month(int by) => setState(() {
    final month = DateTime(_day.year, _day.month + by);
    final last = DateUtils.getDaysInMonth(month.year, month.month);
    _day = DateTime(month.year, month.month, _day.day.clamp(1, last));
  });

  void _take(DateTime day) => Navigator.of(context).pop(day);

  @override
  Widget build(BuildContext context) {
    final first = DateTime(_day.year, _day.month);
    final days = DateUtils.getDaysInMonth(first.year, first.month);
    final today = DateUtils.dateOnly(DateTime.now());
    const width = 44.0;
    Widget cell(int number) {
      final day = DateTime(first.year, first.month, number);
      if (number < 1 || number > days) {
        return const SizedBox(width: width, height: Sizes.panelRow);
      }
      return Semantics(
        label: dayOf(day),
        selected: day == _day,
        child: InkWell(
          canRequestFocus: false,
          onTap: () => _take(day),
          borderRadius: Corners.tab,
          child: Container(
            width: width,
            height: Sizes.panelRow,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: day == _day ? context.hereBand : null,
              borderRadius: Corners.tab,
            ),
            child: ExcludeSemantics(
              child: Text(
                '$number',
                style: TextStyle(
                  fontFeatures: Lettering.lining,
                  color: day == today ? Palette.blueWords : null,
                  fontWeight: day == today ? FontWeight.w700 : null,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        for (final (key, days) in const <(LogicalKeyboardKey, int)>[
          (LogicalKeyboardKey.arrowLeft, -1),
          (LogicalKeyboardKey.keyH, -1),
          (LogicalKeyboardKey.arrowRight, 1),
          (LogicalKeyboardKey.keyL, 1),
          (LogicalKeyboardKey.arrowUp, -7),
          (LogicalKeyboardKey.keyK, -7),
          (LogicalKeyboardKey.arrowDown, 7),
          (LogicalKeyboardKey.keyJ, 7),
        ])
          SingleActivator(key): () => _go(days),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => _month(-1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => _month(1),
        const SingleActivator(LogicalKeyboardKey.enter): () => _take(_day),
      },
      child: Focus(
        autofocus: true,
        child: PanelDialog(
          title: '${months[first.month - 1]} ${first.year}',
          trailing: <Widget>[
            MarkButton(
              MarkShape.chevronLeft,
              tooltip: 'The month before  (Page Up)',
              onPressed: () => _month(-1),
            ),
            MarkButton(
              MarkShape.chevronRight,
              tooltip: 'The month after  (Page Down)',
              onPressed: () => _month(1),
            ),
          ],
          onClose: () => Navigator.of(context).pop(),
          // The seven days, and as much round them as rows have.
          width: 7 * width + 2 * _around,
          padding: const EdgeInsets.fromLTRB(_around, 10, _around, _around),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final day in weekdays)
                    SizedBox(
                      width: width,
                      child: Text(
                        day.substring(0, 2),
                        textAlign: TextAlign.center,
                        style: Lettering.aside,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              // Six weeks, whatever the month needs, so it holds still.
              for (var week = 0; week < 6; week++)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (var day = 0; day < 7; day++)
                      cell(week * 7 + day + 2 - first.weekday),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Round the days.
  static const double _around = 8;
}

/// Asks for a time of day, from [initial], typed as hours and minutes.
Future<TimeOfDay?> askForTime(BuildContext context, TimeOfDay initial) =>
    showAppDialog<TimeOfDay>(
      context: context,
      builder: (context) => _TimeDialog(initial: initial),
    );

class _TimeDialog extends StatefulWidget {
  const _TimeDialog({required this.initial});

  final TimeOfDay initial;

  @override
  State<_TimeDialog> createState() => _TimeDialogState();
}

class _TimeDialogState extends State<_TimeDialog> {
  late final TextEditingController _typed = TextEditingController(
    text: _shown(widget.initial),
  );

  bool _wrong = false;

  static String _shown(TimeOfDay time) => clock(time.hour, time.minute);

  /// The time [typed] says — "9:05", "09.05" or "0905" — or null if it is
  /// none.
  static TimeOfDay? parse(String typed) {
    final match = RegExp(r'^(\d{1,2})[:.]?(\d{2})$').firstMatch(typed.trim());
    if (match == null) return null;
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    if (hour > 23 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  void _finish() {
    final time = parse(_typed.text);
    if (time == null) {
      setState(() => _wrong = true);
      return;
    }
    Navigator.of(context).pop(time);
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PanelDialog(
    title: 'Time',
    width: PanelDialog.minWidth,
    line: TypeLine(
      label: 'Hours and minutes, as 14:30',
      bare: true,
      padding: Sizes.panelPadding,
      controller: _typed,
      autofocus: true,
      // Said where it was typed, once it was taken for one.
      trailing: _wrong
          ? Text('not a time', style: Lettering.label(color: Palette.redWords))
          : null,
      onChanged: (_) {
        if (_wrong) setState(() => _wrong = false);
      },
      onSubmitted: (_) => _finish(),
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _finish, child: const Text('Set')),
    ],
  );
}
