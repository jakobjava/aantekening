/// The pages written on lately in the layer, as pictures under the days they
/// were written on — or, a turn further, a calendar with the pages of each day,
/// and all that happened to the notes; of every page, or of those with a tag.
/// The page the cursor is on shows at once: Enter stays there, Esc goes back to
/// where one was.
library;

import 'dart:async';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/open_chat.dart';
import '../files/bin_view.dart';
import '../files/section_files.dart';
import '../layer/film.dart';
import '../layer/layer.dart';
import '../layer/layer_pane.dart';
import '../layer/page_look.dart';
import '../library/library_contents.dart';
import '../look/dates.dart';
import '../look/thing_icons.dart';
import '../modes/mode_keys.dart';
import '../providers.dart';
import '../shell/library_menu.dart' show pageTitleOrPlaceholder;
import 'history_rows.dart';
import 'month_grid.dart';
import 'tag_strip.dart';
import 'tags_dialog.dart';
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

/// The ways to see what was done lately.
enum _Turn {
  pictures('Pictures', 'as pictures'),
  calendar('Calendar', 'by date'),
  history('History', 'all that happened');

  const _Turn(this.label, this.said);

  final String label;

  /// What going to it is called, for its key.
  final String said;

  _Turn get next => values[(index + 1) % values.length];
}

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

  /// All that happened, as it was then too; and as it shows, by the day.
  List<Activity>? _happened;
  List<HistoryPart> _history = const <HistoryPart>[];

  /// The tag the pages have that show, or null for every page.
  String? _tag;

  Map<String, TimelineEntry> _entries = const <String, TimelineEntry>{};
  Map<String, Color> _colours = const <String, Color>{};

  /// The pages by the day they are of, the first of a day first.
  Map<DateTime, List<TimelineEntry>> _days =
      const <DateTime, List<TimelineEntry>>{};

  /// What shows; in the calendar the day the cursor is on, and whether the keys
  /// have gone on into the pages of that day.
  _Turn _turn = _Turn.pictures;
  bool get _calendar => _turn == _Turn.calendar;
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
    ...switch (_turn) {
      _Turn.pictures => (_listed?.keys ?? const <String>[]).where(
        _entries.containsKey,
      ),
      _Turn.calendar => _ofDay.map((entry) => entry.page.id),
      _Turn.history => _lines.map((line) => line.key),
    },
  ];

  Iterable<Activity> get _lines => _history.expand((part) => part.shown);

  @override
  String? get start {
    if (_turn == _Turn.history) {
      return (_lines.where((line) => line.page?.id == _open).firstOrNull ??
              _lines.firstOrNull)
          ?.key;
    }
    return order.contains(_open) ? _open : order.firstOrNull;
  }

  /// What happened that the cursor is on, in the history.
  Activity? get _line => _turn == _Turn.history
      ? _lines.where((line) => line.key == at).firstOrNull
      : null;

  /// The page the cursor is on: in the calendar, of the day it is on the one
  /// that shows, or the first.
  TimelineEntry? get _entry {
    if (_turn == _Turn.history) return _entries[_line?.page?.id];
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
    if (_line case final line? when line.page == null) return _openLine(line);
    if (_entry == null) return;
    _follow(now: true);
    _layer.close();
  }

  /// Opens what is no page: a file in the program for it, a chat beside the
  /// page, what went into the bin there.
  void _openLine(Activity line) {
    if (line.file case final file?) {
      unawaited(openSectionFile(context, ref, file));
    } else if (line.chat case final chat?) {
      _toChat(chat);
    } else if (line.kind == ActivityKind.binned) {
      showBin(ref);
    }
  }

  void _toChat(ChatRef chat) {
    _layer.close();
    unawaited(openKeptChat(context, chat.id));
  }

  // ------------------------------------------------------------------ tags

  /// Shows the pages with [tag], or every page.
  void _showTag(String? tag) {
    if (!mounted || tag == _tag) return;
    setState(() {
      _tag = tag;
      _from = null;
      _listed = null;
      _within = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_calendar) {
        cursor.put(MonthGrid.idOf(_day));
      } else if (start case final id?) {
        cursor.put(id);
      }
      cursor.show();
    });
  }

  void _stepTag(int by) {
    final names = <String?>[
      null,
      for (final (:name, pages: _)
          in ref.read(tagsProvider).value ?? const <TagCount>[])
        name,
    ];
    _showTag(names[(names.indexOf(_tag) + by).clamp(0, names.length - 1)]);
  }

  KeyLayer _tagKeys(String tag) => tagKeys(context, ref, tag, onTag: _showTag);

  // ------------------------------------------------------------------ keys

  @override
  KeyLayer get keys {
    final entry = _entry;
    final line = _line;
    final tagged = ref.read(tagsProvider).value?.isNotEmpty ?? false;
    final besides = <KeyAction>[
      KeyAction(ModeKey.tab, _turn.next.said, run: () => _turnTo(_turn.next)),
      KeyAction(
        'Shift+${ModeKey.tab}',
        '',
        run: () => _turnTo(_turn.next.next),
        listed: false,
      ),
      KeyAction(
        ']',
        'by tag',
        written: '[ ]',
        run: () => _stepTag(1),
        counted: true,
        enabled: tagged,
      ),
      KeyAction(
        '[',
        '',
        run: () => _stepTag(-1),
        counted: true,
        enabled: tagged,
        listed: false,
      ),
      if (_tag case final tag?) ...<KeyAction>[
        KeyAction(
          'R',
          'rename the tag',
          run: () => unawaited(renameTag(context, ref, tag, _showTag)),
        ),
        KeyAction(
          'X',
          'take it off',
          run: () => unawaited(removeTag(context, ref, tag, _showTag)),
        ),
      ],
      KeyAction(
        '#',
        'its tags',
        run: () => unawaited(
          editPageTags(
            context,
            ref,
            pageId: entry!.page.id,
            title: entry.page.title,
          ),
        ),
        enabled: entry != null,
      ),
      if (line case Activity(:final chat?, :final page) when page != null)
        KeyAction('c', 'the chat', run: () => _toChat(chat)),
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
    if (_turn == _Turn.history) {
      return KeyLayer.of('Recent', <KeyAction>[
        for (final (key, arrow, way) in const <(String, String, AxisDirection)>[
          ('j', ModeKey.down, AxisDirection.down),
          ('k', ModeKey.up, AxisDirection.up),
          ('h', ModeKey.left, AxisDirection.left),
          ('l', ModeKey.right, AxisDirection.right),
        ])
          KeyAction(
            key,
            'about',
            written: 'h j k l',
            run: () => cursor.move(way),
            also: <String>[arrow],
            counted: true,
            listed: key == 'j',
          ),
        KeyAction(ModeKey.enter, 'open', run: _openIt, enabled: line != null),
        ...besides,
      ]);
    }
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

  void _turnTo(_Turn turn) {
    if (turn == _turn) return;
    final page = _entry;
    setState(() {
      _turn = turn;
      _within = false;
    });
    if (_calendar) return _goTo(page == null ? _day : _dayOf(page.date));
    // What there is to go to is known once it has been built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _turn != turn) return;
      final on = turn == _Turn.pictures && order.contains(page?.page.id)
          ? page!.page.id
          : start;
      if (on == null) return;
      cursor
        ..put(on)
        ..show();
    });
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
    if (_turn == _Turn.history) _readHistory();
    if (_listed != null) takeKeys();
    final tags = ref.watch(tagsProvider).value ?? const <TagCount>[];
    place.says(tips: ViewKeys.tipsOf(keys));
    return framed(
      colour: _colours[_entry?.notebookId],
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _head(tags),
          switch (_turn) {
            _Turn.pictures => _pictures(),
            _Turn.calendar => _months(),
            _Turn.history => _allThatHappened(),
          },
        ],
      ),
    );
  }

  /// The ways to see them, and the tags to see those of: beneath, beside a bar
  /// that stands upright.
  Widget _head(List<TagCount> tags) {
    final turns = LayerTurns(
      names: <String>[for (final turn in _Turn.values) turn.label],
      at: _turn.index,
      onTurn: (index) => _turnTo(_Turn.values[index]),
    );
    if (tags.isEmpty) return turns;
    final strip = Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
      child: TagStrip(
        tags: tags,
        tag: _tag,
        onTag: _showTag,
        onMenu: (tag) => _layer.onTop(
          () => openKeyLayer(context, pressed: 'R', layer: () => _tagKeys(tag)),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 620
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[turns, strip],
            )
          : Row(
              children: <Widget>[
                turns,
                const SizedBox(width: 20),
                Expanded(child: strip),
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
    bool shows(TimelineEntry entry) => _tag == null || entry.has(_tag!);
    _entries = <String, TimelineEntry>{
      for (final entry in entries)
        if (shows(entry)) entry.page.id: entry,
    };
    _listed ??= <String, DateTime>{
      for (final entry in ref.read(latelyProvider).where(shows).take(_most))
        entry.page.id: entry.written,
    };
    _days = <DateTime, List<TimelineEntry>>{};
    for (final entry
        in _entries.values.toList()..sort((a, b) => a.date.compareTo(b.date))) {
      (_days[_dayOf(entry.date)] ??= <TimelineEntry>[]).add(entry);
    }
  }

  void _readHistory() {
    final happened = ref.watch(activityProvider).value;
    if (happened == null) return;
    _happened ??= happened;
    // Of a tag, what happened to the pages that have it.
    _history = historyParts(
      _tag == null
          ? _happened!
          : _happened!.where((line) => _entries.containsKey(line.page?.id)),
      now: DateTime.now(),
    );
  }

  Widget _allThatHappened() => _history.isEmpty
      ? LayerPane(
          title: 'History',
          child: NothingHere(_happened == null ? '' : 'Nothing yet'),
        )
      : HistoryRows(
          parts: _history,
          start: start,
          onEnter: (line) {
            cursor.put(line.key);
            _openIt();
          },
        );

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
        child: NothingHere(
          _listed == null
              ? ''
              : _tag == null
              ? 'Nothing written yet'
              : 'No page has this tag',
        ),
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
