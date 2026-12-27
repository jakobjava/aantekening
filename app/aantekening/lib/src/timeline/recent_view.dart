/// The pages written on lately in the layer, as pictures under the days they
/// were written on — or, a turn further, a calendar with the pages of each day.
/// The page the cursor is on shows at once: Enter stays there, Esc goes back to
/// where one was.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../layer/film.dart';
import '../layer/layer.dart';
import '../layer/layer_pane.dart';
import '../layer/page_look.dart';
import '../look/dates.dart';
import '../look/thing_icons.dart';
import '../modes/mode_keys.dart';
import '../providers.dart';
import '../shell/library_menu.dart' show pageTitleOrPlaceholder;
import 'month_grid.dart';
import 'timeline.dart';

/// Opens the pages written on lately in the layer.
void showRecent(WidgetRef ref) {
  final layer = ref.read(layerProvider.notifier);
  layer.open(
    ViewPlace(
      'Recent',
      pressed: layer.openedBy('o'),
      builder: (place) => RecentView(place: place),
      onLeft: ref.read(pageLookProvider.notifier).back,
    ),
  );
}

/// How many of the pages written on last are offered.
const int _most = 40;

class RecentView extends ConsumerStatefulWidget {
  const RecentView({required this.place, super.key});

  final ViewPlace place;

  @override
  ConsumerState<RecentView> createState() => _RecentViewState();
}

class _RecentViewState extends ConsumerState<RecentView>
    with FilmCursor<RecentView> {
  /// The page that was open as this opened, which the cursor starts on.
  late final String? _open = ref.read(selectedPageProvider);

  /// The pages and when each was written on, the last first, as it was when this
  /// opened: a page left for the next is saved, and so written on last, but does
  /// not go to the front for it.
  Map<String, DateTime>? _listed;

  Map<String, TimelineEntry> _entries = const <String, TimelineEntry>{};
  Map<String, Color> _colours = const <String, Color>{};

  /// The pages by the day they are of, the first of a day first.
  Map<DateTime, List<TimelineEntry>> _days =
      const <DateTime, List<TimelineEntry>>{};

  /// Whether it is the calendar that shows; the day the cursor is on there,
  /// and whether the keys have gone on into the pages of that day.
  bool _calendar = false;
  late DateTime _day = _dayOf(DateTime.now());
  bool _within = false;

  PageLook get _look => ref.read(pageLookProvider.notifier);
  LayerController get _layer => ref.read(layerProvider.notifier);

  static DateTime _dayOf(DateTime time) =>
      DateTime(time.year, time.month, time.day);

  List<TimelineEntry> get _ofDay => _days[_day] ?? const <TimelineEntry>[];

  // ---------------------------------------------------------------- cursor

  @override
  ViewPlace get place => widget.place;

  @override
  List<String> get order => <String>[
    if (_calendar)
      for (final entry in _ofDay) entry.page.id
    else
      for (final id in _listed?.keys ?? const <String>[])
        if (_entries.containsKey(id)) id,
  ];

  @override
  String? get start => order.contains(_open) ? _open : order.firstOrNull;

  /// The page the cursor is on: in the calendar, of the day it is on the one
  /// that shows, or the first.
  TimelineEntry? get _entry {
    if (!_calendar || _within) return _entries[at];
    final shown = ref.read(selectedPageProvider);
    final pages = _ofDay;
    return pages.where((entry) => entry.page.id == shown).firstOrNull ??
        pages.firstOrNull;
  }

  @override
  void looked(String id) {
    // From the pages of a day up to the days, which lie over them beside a bar
    // that stands upright.
    final day = MonthGrid.dayOf(cursor.putOn);
    if (_calendar && day != null && (_within || day != _day)) {
      setState(() {
        _day = day;
        _within = false;
      });
    }
    _follow();
  }

  void _follow({bool now = false}) {
    if (_entry case final entry?) {
      _look.at(
        notebookId: entry.notebookId,
        sectionId: entry.page.sectionId,
        pageId: entry.page.id,
        now: now,
      );
    }
  }

  void _openIt() {
    if (_entry == null) return;
    _follow(now: true);
    _layer.close();
  }

  // ------------------------------------------------------------------ keys

  @override
  KeyLayer get keys {
    final entry = _entry;
    final besides = <KeyAction>[
      KeyAction(
        ModeKey.tab,
        _calendar ? 'as pictures' : 'by date',
        run: _turn,
        also: const <String>['Shift+${ModeKey.tab}'],
      ),
      KeyAction(
        't',
        'in a new tab',
        run: () => _look.openInNewTab(entry!.page.id),
        enabled: entry != null,
      ),
      for (final (key, label, stacked) in const <(String, String, bool)>[
        ('v', 'beside', false),
        ('s', 'beneath', true),
      ])
        KeyAction(
          key,
          label,
          run: () => _look.openBeside(
            notebookId: entry!.notebookId,
            sectionId: entry.page.sectionId,
            pageId: entry.page.id,
            stacked: stacked,
          ),
          enabled: entry != null,
        ),
    ];
    if (!_calendar || _within) {
      return KeyLayer.of('Recent', <KeyAction>[
        ...along('the pages'),
        KeyAction(ModeKey.enter, 'open', run: _openIt),
        ...besides,
      ]);
    }
    KeyAction go(
      String key,
      String arrow,
      DateTime Function() to, {
      String? label,
      String? written,
    }) => KeyAction(
      key,
      label ?? '',
      written: written,
      run: () => _goTo(to()),
      also: <String>[arrow],
      counted: true,
      listed: label != null,
    );
    DateTime on(int days) => DateTime(_day.year, _day.month, _day.day + days);
    // The same day of another month, or the last of one that has none such.
    DateTime month(int by) {
      final last = DateTime(_day.year, _day.month + by + 1, 0);
      return DateTime(
        last.year,
        last.month,
        _day.day < last.day ? _day.day : last.day,
      );
    }

    return KeyLayer.of('Recent', <KeyAction>[
      go(
        'l',
        ModeKey.right,
        () => on(1),
        label: 'from day to day',
        written: 'h j k l',
      ),
      go('h', ModeKey.left, () => on(-1)),
      go('j', ModeKey.down, () => on(7)),
      go('k', ModeKey.up, () => on(-7)),
      go('J', '}', () => month(1), label: 'by a month', written: 'J K'),
      go('K', '{', () => month(-1)),
      go('0', '^', DateTime.now, label: 'today'),
      KeyAction(
        ModeKey.enter,
        _ofDay.length > 1 ? 'its pages' : 'open',
        run: () => _enter(_day),
        enabled: entry != null,
      ),
      ...besides,
    ]);
  }

  @override
  bool press(String pressed) {
    // Back out of the pages of a day to the days.
    if (_calendar && _within && pressed == ModeKey.backspace) {
      _goTo(_day);
      return true;
    }
    return super.press(pressed);
  }

  void _turn([int? to]) {
    final entry = _entry;
    setState(() {
      _calendar = to == null ? !_calendar : to == 1;
      _within = false;
    });
    if (_calendar) {
      _goTo(entry == null ? _day : _dayOf(entry.date));
    } else if (entry != null) {
      cursor
        ..put(entry.page.id)
        ..show();
    }
  }

  void _goTo(DateTime day) {
    setState(() {
      _day = _dayOf(day);
      _within = false;
    });
    cursor.put(MonthGrid.idOf(_day));
  }

  /// Opens the page of [day], or goes on to its pages, if it has several.
  void _enter(DateTime day) {
    if (_dayOf(day) != _day) _goTo(day);
    final pages = _ofDay;
    if (pages.length == 1) return _openIt();
    if (pages.isEmpty) return;
    final from = _entry!.page.id;
    setState(() => _within = true);
    cursor
      ..put(from)
      ..show();
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(timelineProvider).value;
    if (entries != null) _read(entries);
    if (_listed != null) takeKeys();
    place.says(tips: ViewKeys.tipsOf(keys));
    return framed(
      colour: _colours[_entry?.notebookId],
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LayerTurns(
            names: const <String>['Pictures', 'Calendar'],
            at: _calendar ? 1 : 0,
            onTurn: _turn,
          ),
          if (_calendar) _months() else _pictures(),
        ],
      ),
    );
  }

  /// What was last read, kept until there is something else to read.
  List<TimelineEntry>? _from;

  void _read(List<TimelineEntry> entries) {
    _colours = <String, Color>{
      for (final notebook
          in ref.watch(notebooksProvider).value ?? const <Notebook>[])
        notebook.id: notebookColour(notebook),
    };
    if (identical(entries, _from)) return;
    _from = entries;
    _entries = <String, TimelineEntry>{
      for (final entry in entries) entry.page.id: entry,
    };
    _listed ??= <String, DateTime>{
      for (final entry in ref.read(latelyProvider).take(_most))
        entry.page.id: entry.written,
    };
    _days = <DateTime, List<TimelineEntry>>{};
    for (final entry
        in entries.toList()..sort((a, b) => a.date.compareTo(b.date))) {
      (_days[_dayOf(entry.date)] ??= <TimelineEntry>[]).add(entry);
    }
  }

  FilmCard _card(TimelineEntry entry, {required String note}) => FilmCard.page(
    id: entry.page.id,
    pageId: entry.page.id,
    title: pageTitleOrPlaceholder(entry.page.title),
    note: note,
    starts: entry.page.id == start,
    onEnter: () {
      _within = _calendar;
      cursor.put(entry.page.id);
      _openIt();
    },
  );

  Widget _pictures() {
    final now = DateTime.now();
    final parts = <FilmPart>[];
    for (final id in order) {
      final entry = _entries[id]!;
      final written = _listed![id]!;
      final day = daySaid(written, now: now);
      if (parts.lastOrNull?.title != day) {
        parts.add((title: day, aside: null, cards: <FilmCard>[]));
      }
      parts.last.cards.add(
        _card(entry, note: '${entry.section}  ${timeOf(written)}'),
      );
    }
    if (parts.isEmpty) {
      return LayerPane(
        title: 'Lately',
        child: NothingHere(_listed == null ? '' : 'Nothing written yet'),
      );
    }
    return Film(
      parts: <FilmPart>[
        for (final (:title, aside: _, :cards) in parts)
          (title: title, aside: '${cards.length}', cards: cards),
      ],
    );
  }

  Widget _months() {
    final inMonth = _days.entries
        .where(
          (day) => day.key.year == _day.year && day.key.month == _day.month,
        )
        .fold(0, (sum, day) => sum + day.value.length);
    final pages = _ofDay;
    final grid = SpotPane(
      title: '${months[_day.month - 1]} ${_day.year}',
      aside: inMonth == 1 ? '1 page' : '$inMonth pages',
      child: MonthGrid(
        month: _day,
        today: DateTime.now(),
        coloursOf: (day) => <Color>{
          for (final entry in _days[day] ?? const <TimelineEntry>[])
            ?_colours[entry.notebookId],
        }.toList(),
        onEnter: _enter,
      ),
    );
    final day = LayerPane(
      title: daySaid(_day, now: DateTime.now()),
      aside: pages.isEmpty ? null : '${pages.length}',
      child: pages.isEmpty
          ? const NothingHere('Nothing written')
          : FilmStrip(
              cards: <FilmCard>[
                for (final entry in pages)
                  _card(entry, note: '${entry.section}  ${timeOf(entry.date)}'),
              ],
            ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        const wide = MonthGrid.width + LayerPane.sides;
        // One beneath the other beside an upright bar.
        if (constraints.maxWidth < wide + 280) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              grid,
              const SizedBox(height: paneGap),
              day,
            ],
          );
        }
        return LevelRow(
          gap: paneGap,
          shares: <double>[wide, constraints.maxWidth - paneGap - wide],
          children: <Widget>[grid, day],
        );
      },
    );
  }
}
