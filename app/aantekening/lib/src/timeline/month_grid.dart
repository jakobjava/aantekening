/// A month as a calendar has it, its weeks beginning on Monday, with a line in
/// their notebooks' colours under the days there are pages of.
library;

import 'package:flutter/material.dart';

import '../layer/field_cursor.dart';
import '../look/cursor_list.dart';
import '../look/here.dart';
import '../look/palette.dart';

class MonthGrid extends StatelessWidget {
  const MonthGrid({
    required this.month,
    required this.today,
    required this.coloursOf,
    required this.onEnter,
    super.key,
  });

  /// Any day of it.
  final DateTime month;
  final DateTime today;

  /// The colours of the notebooks the pages of a day are in: none for a day
  /// there are no pages of.
  final List<Color> Function(DateTime day) coloursOf;
  final ValueChanged<DateTime> onEnter;

  /// How wide a day is, and between one and the next.
  static const double _day = 46;
  static const double _apart = 3;

  /// As wide as it is where there is room.
  static const double width = 7 * _day + 6 * _apart;

  /// As many weeks as any month reaches into: a shorter one leaves the last
  /// empty, for the page beside the layer to stay where it is.
  static const int _weeks = 6;

  static const List<String> _names = <String>[
    'Mo',
    'Tu',
    'We',
    'Th',
    'Fr',
    'Sa',
    'Su',
  ];

  /// What tells [day] from the other places the cursor goes between.
  static String idOf(DateTime day) => 'day ${day.year}-${day.month}-${day.day}';

  /// The day [id] tells, or null if it is no day's.
  static DateTime? dayOf(String? id) {
    if (id == null || !id.startsWith('day ')) return null;
    final parts = id.substring(4).split('-').map(int.parse).toList();
    return DateTime(parts[0], parts[1], parts[2]);
  }

  @override
  Widget build(BuildContext context) {
    final before = DateTime(month.year, month.month).weekday - 1;
    final days = DateTime(month.year, month.month + 1, 0).day;
    Widget week(List<Widget> cells) => Row(
      children: <Widget>[
        for (final (index, cell) in cells.indexed) ...<Widget>[
          if (index > 0) const SizedBox(width: _apart),
          Expanded(child: cell),
        ],
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        week(<Widget>[
          for (final name in _names)
            Center(child: Text(name, style: Lettering.aside)),
        ]),
        for (var i = 0; i < _weeks; i++) ...<Widget>[
          const SizedBox(height: _apart),
          week(<Widget>[
            for (var j = 0; j < 7; j++)
              switch (i * 7 + j - before + 1) {
                final day when day >= 1 && day <= days => _Day(
                  DateTime(month.year, month.month, day),
                  isToday:
                      day == today.day &&
                      month.month == today.month &&
                      month.year == today.year,
                  colours: coloursOf(DateTime(month.year, month.month, day)),
                  onEnter: onEnter,
                ),
                _ => const SizedBox.shrink(),
              },
          ]),
        ],
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(
    this.day, {
    required this.isToday,
    required this.colours,
    required this.onEnter,
  });

  final DateTime day;
  final bool isToday;
  final List<Color> colours;
  final ValueChanged<DateTime> onEnter;

  static const double _height = 34;

  @override
  Widget build(BuildContext context) => CursorSpot(
    id: MonthGrid.idOf(day),
    onEnter: () => onEnter(day),
    builder: (context, {required here}) => Semantics(
      button: true,
      selected: here,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => onEnter(day),
          canRequestFocus: false,
          hoverColor: here ? context.hereBand : Palette.raised,
          borderRadius: Corners.row,
          child: SizedBox(
            height: CursorList.scaled(context, _height),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Text(
                  '${day.day}',
                  style: TextStyle(
                    color: isToday
                        ? Palette.blueWords
                        : here || colours.isNotEmpty
                        ? Palette.text
                        : Palette.dim,
                    fontWeight: isToday ? FontWeight.w700 : null,
                    fontFeatures: Lettering.lining,
                  ),
                ),
                Positioned(
                  bottom: 4,
                  child: Row(
                    children: <Widget>[
                      for (final colour in colours.take(3))
                        Container(
                          width: colours.length > 1 ? 9 : 14,
                          height: 3,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: Here.seen(colour),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
