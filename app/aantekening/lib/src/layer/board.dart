/// A board: a place in the layer where things are set, each in a row of samples
/// that look as what they give or with a slider, by its letter, by going from
/// row to row, or with the pointer (ADR 73).
library;

import 'package:flutter/widgets.dart';

import '../modes/mode_keys.dart';
import 'field_cursor.dart';
import 'layer.dart';

/// What the layer does once a key has chosen something on a board.
enum After {
  /// It goes, having done what was asked of it — unless one has begun to look
  /// about on the board, from row to row or with the pointer.
  done,

  /// It stays, for the next.
  stays,

  /// It goes: what was taken up is there to be used.
  leaves,
}

/// One of the things a row offers, drawn as it looks.
@immutable
class Sample {
  const Sample(
    this.label, {
    required this.look,
    required this.run,
    this.key,
    this.checked = false,
    this.enabled = true,
    this.after = After.done,
    this.stepped = true,
    this.parted = false,
  });

  /// What it is, for a tooltip and a screen reader.
  final String label;
  final Widget look;
  final VoidCallback run;

  /// The key that chooses it, as [ModeKey.of] names it.
  final String? key;

  /// Whether it is what is chosen, or is on.
  final bool checked;
  final bool enabled;
  final After after;

  /// Whether one comes to it going on along the row: not to what asks for more.
  final bool stepped;

  /// Whether it stands a little apart from the one before: another kind of
  /// thing.
  final bool parted;
}

/// One thing to set on a board.
@immutable
sealed class BoardRow {
  const BoardRow(
    this.name, {
    required this.id,
    this.key,
    this.written,
    this.onKey,
    this.goes = true,
    this.after = After.stays,
    this.enabled = true,
    this.named = true,
  });

  /// What is set; empty where there is no word for it.
  final String name;

  /// Whether that is written before it: not where one sees it from what stands
  /// there.
  final bool named;

  /// Tells it from the other rows.
  final String id;

  /// The letter that goes to it, or does something there and then.
  final String? key;

  /// The keys as they are written, where they are not [key].
  final String? written;

  /// What its letter does, if more than go there.
  final VoidCallback? onKey;

  /// Whether its letter goes to it: one that sets the next thing there is to
  /// set leaves the cursor where it was.
  final bool goes;

  /// What the layer does once its letter was pressed.
  final After after;
  final bool enabled;

  /// Sets it [by] further, or back for a negative [by].
  void step(int by);
}

/// A row of samples, one of which is chosen, or some of which are on.
class SampleRow extends BoardRow {
  const SampleRow(
    super.name, {
    required super.id,
    required this.samples,
    super.key,
    super.written,
    super.onKey,
    super.goes,
    super.after,
    super.enabled,
    super.named,
    this.reach = false,
    this.many = false,
    this.small = false,
    this.even = false,
    this.onStep,
  });

  final List<Sample> samples;

  /// Whether the keys of its samples choose them wherever on the board one is.
  final bool reach;

  /// Whether each is on or off by itself, so that there is no next one.
  final bool many;

  /// Whether they are colours: small, and chosen with a ring round them.
  final bool small;

  /// Whether they share the width of the row evenly.
  final bool even;

  /// What going on along it does, where that is not choosing the next.
  final ValueChanged<int>? onStep;

  Sample? sampleFor(String pressed) =>
      samples.where((sample) => sample.key == pressed).firstOrNull;

  @override
  void step(int by) {
    if (onStep case final step?) return step(by);
    if (many) return;
    final all = <Sample>[
      for (final sample in samples)
        if (sample.enabled && sample.stepped) sample,
    ];
    if (all.isEmpty) return;
    final at = all.indexWhere((sample) => sample.checked);
    all[at < 0 ? (by > 0 ? 0 : all.length - 1) : (at + by) % all.length].run();
  }
}

/// A slider, over [stops] that stand evenly along it.
class SlideRow extends BoardRow {
  const SlideRow(
    super.name, {
    required super.id,
    required this.value,
    required this.stops,
    required this.said,
    required this.onSet,
    required this.onStep,
    this.snaps = false,
    this.wedge = false,
    this.onHeld,
    super.key,
    super.written = ', .',
    super.onKey,
    super.goes,
    super.enabled,
    super.named,
  });

  final double value;
  final List<double> stops;

  /// How [value] is written beside it.
  final String Function(double value) said;
  final ValueChanged<double> onSet;
  final ValueChanged<int> onStep;

  /// Whether it is always at one of [stops].
  final bool snaps;

  /// Whether it is drawn thin at its start and thick at its end, as what it
  /// sets is.
  final bool wedge;

  /// Told as the pointer takes hold of it, and as it lets go: what is set on
  /// the way is one thing done.
  final ValueChanged<bool>? onHeld;

  @override
  void step(int by) => onStep(by);

  /// What it is at a stop [by] further, or back for a negative [by].
  double beside(int by) {
    final at = stops.indexWhere((stop) => stop >= value);
    return stops[((at < 0 ? stops.length - 1 : at) + by).clamp(
      0,
      stops.length - 1,
    )];
  }

  /// Where [value] is along it, from 0 to 1.
  double get level {
    if (value <= stops.first) return 0;
    if (value >= stops.last) return 1;
    final next = stops.indexWhere((stop) => stop >= value);
    final from = stops[next - 1];
    return (next - 1 + (value - from) / (stops[next] - from)) /
        (stops.length - 1);
  }

  /// What is set at [level] of it.
  double valueAt(double level) {
    final along = level.clamp(0.0, 1.0) * (stops.length - 1);
    if (snaps) return stops[along.round()];
    final from = along.floor().clamp(0, stops.length - 2);
    return stops[from] + (stops[from + 1] - stops[from]) * (along - from);
  }
}

/// Rows that belong together, under a name.
@immutable
class BoardPane {
  const BoardPane(
    this.title,
    this.rows, {
    this.aside,
    this.sight,
    this.share = 1,
    this.least = 430,
  });

  /// What is written along its top; empty, it has no head.
  final String title;

  /// What is said at the end of its head: what is chosen there, in words.
  final String? aside;
  final List<BoardRow> rows;

  /// What there is to see above its rows: what is set, as it will be.
  final Widget? sight;

  /// How much of the width it takes beside the others, and the least it can do
  /// with.
  final double share;
  final double least;
}

/// What a key does on a board, and what the layer does then.
typedef BoardKey = ({VoidCallback run, After after});

/// What is set in one place, as it stands just now.
@immutable
class Board {
  const Board(
    this.title,
    this.panes, {
    required this.start,
    required this.tips,
    this.digits,
    this.keys = const <String, BoardKey>{},
    this.onDone,
    this.leavesPage = false,
    this.strip = false,
    this.heard,
  });

  final String title;
  final List<BoardPane> panes;

  /// The row the cursor starts on, by its id: always the same one, for the keys
  /// pressed next to do what they did last time.
  final String start;

  /// The row a digit is of while the one the cursor is on has none for it.
  final String? digits;

  /// Keys that do something wherever on it one is, and are no row's letter. One
  /// that goes from row to row does so only once one has begun to look about.
  final Map<String, BoardKey> keys;

  /// The keys named along the foot, each with two spaces and what it does.
  final List<String> tips;

  /// What Enter does before the layer goes.
  final VoidCallback? onDone;

  /// Whether the page is drawn on beneath it, to try what is set.
  final bool leavesPage;

  /// Whether it is there beside what one goes on doing, as
  /// [LayerPlace.strip] says, and whether the keys are still for it.
  final bool strip;
  final ValueGetter<bool>? heard;

  Iterable<BoardRow> get rows => panes.expand((pane) => pane.rows);

  BoardRow? row(String? id) => rows.where((row) => row.id == id).firstOrNull;

  /// Whether [pressed] is a letter of its own wherever on it one is.
  bool answers(String pressed) =>
      keys.containsKey(pressed) ||
      rows.any(
        (row) =>
            row.key == pressed ||
            row is SampleRow && row.reach && row.sampleFor(pressed) != null,
      );
}

/// A board as a place of the layer.
///
/// A key is, in this order: what the row the cursor is on has for it, if it is
/// a digit or follows on that row's letter; j or k, to the next row; a letter
/// of the board; and less or more of what the row sets.
class BoardPlace extends LayerPlace {
  BoardPlace(this.pressed, this.board, this.changes, this._layer, {String? at})
    : _reached = at,
      cursor = FieldCursor(at: at ?? board().start);

  @override
  final String pressed;

  /// What is on it just now.
  final Board Function() board;

  /// Told when what it shows was changed otherwise than from it.
  final Listenable changes;
  final LayerController _layer;

  /// Which row one is on.
  final FieldCursor cursor;

  @override
  String get title => board().title;

  @override
  bool get leavesPage => board().leavesPage;

  @override
  bool get strip => board().strip;

  @override
  bool get heard => board().heard?.call() ?? true;

  /// Whether one has begun to look about on it: then it stays until it is sent
  /// away.
  bool _looking = false;

  /// The row whose letter was pressed just now: the next key is of that row,
  /// whatever the letter does elsewhere.
  String? _reached;

  static const Map<String, int> _rows = <String, int>{
    'j': 1,
    'k': -1,
    ModeKey.down: 1,
    ModeKey.up: -1,
  };

  static const Map<String, int> _steps = <String, int>{
    '.': 1,
    ',': -1,
    ']': 1,
    '[': -1,
    ModeKey.right: 1,
    ModeKey.left: -1,
  };

  @override
  bool press(String pressed) {
    final board = this.board();
    final reached = _reached;
    _reached = null;
    final on = _on(board);
    final own = on is SampleRow ? on.sampleFor(pressed) : null;
    final digit = pressed.length == 1 && int.tryParse(pressed) != null;
    if (own != null && (digit || reached == on?.id)) return _take(own);

    // Until one looks about, a letter does what it always did.
    if (_rows[pressed] case final by?
        when _looking || !board.answers(pressed)) {
      _move(board, by);
      return true;
    }
    if (_letter(board, on, pressed)) return true;
    if (_steps[pressed] ?? _across(board, pressed) case final by?) {
      on?.step(by);
      _changed();
      return true;
    }
    if (own != null) return _take(own);
    if (digit) {
      if (board.row(board.digits) case final SampleRow row when row.enabled) {
        if (row.sampleFor(pressed) case final sample?) return _take(sample);
      }
    }
    if (pressed == ModeKey.enter) {
      board.onDone?.call();
      _layer.done();
      return true;
    }
    return false;
  }

  /// h and l go along the row as well, on a board that has nothing for either.
  static int? _across(Board board, String pressed) => switch (pressed) {
    'h' || 'l' when !board.answers('h') && !board.answers('l') =>
      pressed == 'l' ? 1 : -1,
    _ => null,
  };

  bool _letter(Board board, BoardRow? on, String pressed) {
    for (final row in board.rows) {
      if (row.key != pressed) continue;
      if (!row.enabled) return true;
      if (!row.goes) {
        row.onKey?.call();
      } else {
        // Pressed again, it goes on along the row.
        if (identical(row, on)) {
          row.step(1);
        } else {
          row.onKey?.call();
        }
        _put(row.id);
        _reached = row.id;
      }
      _then(row.after);
      return true;
    }
    if (board.keys[pressed] case (:final run, :final after)) {
      run();
      // The row it brought on, if it did, is gone to as by its own letter.
      final brought = this
          .board()
          .rows
          .where((row) => row.key == pressed && row.goes && row.enabled)
          .firstOrNull;
      if (brought != null) {
        _put(brought.id);
        _reached = brought.id;
      }
      _then(after);
      return true;
    }
    for (final row in board.rows) {
      if (row is! SampleRow || !row.reach) continue;
      if (row.sampleFor(pressed) case final sample?) {
        return !row.enabled || _take(sample);
      }
    }
    return false;
  }

  bool _take(Sample sample) {
    if (!sample.enabled) return true;
    sample.run();
    _then(sample.after);
    return true;
  }

  void _then(After after) {
    if (after == After.leaves || after == After.done && !_looking) {
      _layer.done();
    } else {
      _changed();
    }
  }

  void _move(Board board, int by) {
    _looking = true;
    final rows = <BoardRow>[
      for (final row in board.rows)
        if (row.enabled) row,
    ];
    final at = rows.indexWhere((row) => row.id == _on(board)?.id) + by;
    if (at >= 0 && at < rows.length) _put(rows[at].id);
  }

  void _put(String id) => cursor
    ..put(id)
    ..show();

  /// The row the cursor is on: where it was put, or while that has nothing to
  /// set the one before it.
  BoardRow? _on(Board board) {
    final rows = board.rows.toList();
    final at = rows.indexWhere((row) => row.id == cursor.putOn);
    for (var i = at; i >= 0; i--) {
      if (rows[i].enabled) return rows[i];
    }
    return rows.where((row) => row.enabled).firstOrNull;
  }

  /// Shows what has come of it.
  void _changed() {
    if (_on(board()) case final on?) cursor.put(on.id);
    _layer.again();
  }

  /// Chooses [sample] of [row] with the pointer.
  void choose(BoardRow row, Sample sample) {
    _looking = true;
    cursor.put(row.id);
    sample.run();
    _changed();
  }

  /// Goes to [row] with the pointer.
  void goTo(BoardRow row) {
    _looking = true;
    cursor.put(row.id);
  }

  /// Sets [row] to [level] of its slider with the pointer.
  void slide(SlideRow row, double level) {
    goTo(row);
    final value = row.valueAt(level);
    if (value != row.value) row.onSet(value);
    _changed();
  }
}
