import 'dart:io';
import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:test/test.dart';

/// Agents' changes and the person's edits, made at random to one text box,
/// changes switched on and off and let go of at random, the page written
/// and read back: what is shown is always what a plain model of the same
/// steps shows — one that follows every letter by who wrote it and what
/// hid it — with every change as it is, and with each switched the other
/// way (ADR 59).
///
/// Every letter written is one never written before, so that what the
/// person kept, deleted and added is plain from the text alone.
///
/// `AANTEKENING_FUZZ=20000 dart test test/agent_changes_fuzz_test.dart`
/// tries more.
void main() {
  final rounds =
      int.tryParse(Platform.environment['AANTEKENING_FUZZ'] ?? '') ?? 1500;

  test('what is shown is always what the model shows', () {
    final random = math.Random(59);
    var steps = 0;
    for (var round = 0; round < rounds ~/ 10; round++) {
      steps += _Run(random).go(24);
    }
    expect(steps, greaterThan(rounds));
  });
}

/// A letter or a paragraph's beginning, in the model.
final class _Piece {
  _Piece(this.letter, {this.addedBy}) : hiddenBy = <String>{};

  _Piece.copy(_Piece other)
    : letter = other.letter,
      addedBy = other.addedBy,
      hiddenBy = <String>{...other.hiddenBy};

  /// The letter, or null for a paragraph's beginning.
  final String? letter;
  String? addedBy;
  final Set<String> hiddenBy;

  bool get isBreak => letter == null;

  bool shownWith(Set<String> off) =>
      (addedBy == null || !off.contains(addedBy)) &&
      hiddenBy.every(off.contains);
}

final class _Run {
  _Run(this.random);

  final math.Random random;
  int _nextLetter = 0x4E00;
  int _nextChange = 1;

  /// The model: the box's pieces, and its changes, on or off, in order.
  List<_Piece> pieces = <_Piece>[];
  final Map<String, bool> changes = <String, bool>{};

  late PageDocument page;

  String _letter() => String.fromCharCode(_nextLetter++);

  /// Some new letters, paragraphs apart by a new line now and then — never
  /// at either end, nor two together.
  String _text(int most, {bool lines = true}) {
    final length = random.nextInt(most + 1);
    final text = StringBuffer();
    for (var i = 0; i < length; i++) {
      if (lines && i > 0 && i < length - 1 && random.nextInt(4) == 0) {
        text.write('\n');
      }
      text.write(_letter());
    }
    return text.toString();
  }

  Set<String> get _off => <String>{
    for (final MapEntry(:key, :value) in changes.entries)
      if (!value) key,
  };

  /// Which pieces the model shows while [off] are off: as the page does, a
  /// hidden beginning is shown if there is no paragraph before it to join
  /// and something of its own is shown.
  List<bool> _shownFlags(List<_Piece> pieces, Set<String> off) {
    final shown = List<bool>.filled(pieces.length, false);
    var anyBlock = false;
    for (var i = 0; i < pieces.length; i++) {
      var visible = pieces[i].shownWith(off);
      if (pieces[i].isBreak) {
        if (!visible && !anyBlock) {
          for (var j = i + 1; j < pieces.length && !pieces[j].isBreak; j++) {
            if (pieces[j].shownWith(off)) {
              visible = true;
              break;
            }
          }
        }
        if (visible) anyBlock = true;
      }
      shown[i] = visible;
    }
    return shown;
  }

  /// What the model shows while [off] are off: null for nothing at all.
  String? _modelShows(Set<String> off) {
    final shown = _shownFlags(pieces, off);
    final text = StringBuffer();
    var first = true;
    var anyLetter = false;
    for (var i = 0; i < pieces.length; i++) {
      if (!shown[i]) continue;
      final piece = pieces[i];
      if (piece.isBreak) {
        if (!first) text.write('\n');
        first = false;
      } else {
        text.write(piece.letter);
        anyLetter = true;
      }
    }
    return anyLetter ? text.toString() : null;
  }

  /// The paragraphs the model shows, empty ones and all.
  List<String> _modelParagraphs() {
    final shown = _shownFlags(pieces, _off);
    final paragraphs = <StringBuffer>[];
    for (var i = 0; i < pieces.length; i++) {
      if (!shown[i]) continue;
      if (pieces[i].isBreak) {
        paragraphs.add(StringBuffer());
      } else {
        paragraphs.last.write(pieces[i].letter);
      }
    }
    return <String>[for (final paragraph in paragraphs) '$paragraph'];
  }

  static String? _pageShows(PageDocument page) {
    final box = page.elementById('b');
    if (box is! TextElement) return null;
    return <String>[for (final block in box.blocks) block.plainText].join('\n');
  }

  void _check(String step) {
    expect(_pageShows(page), _modelShows(_off), reason: '$step, as it is');
    // Each change switched the other way shows what the model does then.
    for (final MapEntry(key: change, value: on) in changes.entries) {
      final off = <String>{..._off};
      on ? off.add(change) : off.remove(change);
      expect(
        _pageShows(page.withAgentChangeSwitched(change, on: !on)),
        _modelShows(off),
        reason: '$step, with $change switched ${on ? 'off' : 'on'}',
      );
    }
    expect(
      _pageShows(_allOff(page)),
      _modelShows(changes.keys.toSet()),
      reason: '$step, with every change off',
    );
  }

  PageDocument _allOff(PageDocument page) {
    var off = page;
    for (final change in changes.keys) {
      off = off.withAgentChangeSwitched(change, on: false);
    }
    return off;
  }

  /// Makes up to [most] steps; how many it made.
  int go(int most) {
    final paragraphs = <String>[
      for (var i = 0, n = 1 + random.nextInt(3); i < n; i++)
        _text(5, lines: false).padRight(1, _letter()),
    ];
    pieces = <_Piece>[
      for (final paragraph in paragraphs) ...<_Piece>[
        _Piece(null),
        for (final unit in paragraph.runes) _Piece(String.fromCharCode(unit)),
      ],
    ];
    page = PageDocument(
      id: 'p',
      elements: <NoteElement>[
        TextElement(
          id: 'b',
          frame: const Frame(x: 0, y: 0, width: 400, height: 100),
          createdAt: 0,
          updatedAt: 0,
          blocks: <TextBlock>[
            for (final paragraph in paragraphs) TextBlock.plain(paragraph),
          ],
        ),
      ],
    );
    _check('at first');
    for (var step = 0; step < most; step++) {
      if (_modelShows(_off) == null && _allOff(page).elementById('b') == null) {
        return step;
      }
      final String done;
      switch (random.nextInt(10)) {
        case 0 || 1 || 2:
          done = _agentReplaces();
        case 3 || 4 || 5:
          done = _personEdits();
        case 6 || 7:
          done = _switches();
        case 8:
          done = _letsGo();
        default:
          page = PageDocument.decode(page.encode());
          done = 'written and read back';
      }
      if (done.isEmpty) continue;
      if (pieces.where((piece) => !piece.isBreak).isEmpty) return step + 1;
      _check('after step $step: $done');
    }
    return most;
  }

  /// The indices of the pieces shown, but for the first beginning, which
  /// shows as nothing.
  List<int> _shownIndices() {
    final shown = _shownFlags(pieces, _off);
    final indices = <int>[
      for (var i = 0; i < pieces.length; i++)
        if (shown[i]) i,
    ];
    return indices.isEmpty ? indices : indices.sublist(1);
  }

  /// The first piece shown: the box's first paragraph's beginning.
  int _firstShown() => _shownFlags(pieces, _off).indexOf(true);

  String _agentReplaces() {
    final shown = _shownIndices();
    final letters = <int>[
      for (var k = 0; k < shown.length; k++)
        if (!pieces[shown[k]].isBreak) k,
    ];
    if (letters.isEmpty) return '';
    var from = letters[random.nextInt(letters.length)];
    var to = letters[random.nextInt(letters.length)];
    if (from > to) (from, to) = (to, from);
    if (to - from > 8) to = from + random.nextInt(3);
    while (pieces[shown[to]].isBreak) {
      to--;
    }
    final find = <String>[
      for (var k = from; k <= to; k++) pieces[shown[k]].letter ?? '\n',
    ].join();
    final replacement = _text(4);
    final change = 'c${_nextChange++}';
    page = (AgentEdit(
      page,
      AgentChange(id: change, by: 'fuzz', at: 0),
    )..replace(find, replacement)).finish();
    final first = shown[from];
    final last = shown[to];
    final visible = _shownFlags(pieces, _off);
    for (var i = first; i <= last; i++) {
      if (visible[i]) pieces[i].hiddenBy.add(change);
    }
    pieces.insertAll(last + 1, <_Piece>[
      for (final unit in replacement.runes)
        unit == 0x0A
            ? _Piece(null, addedBy: change)
            : _Piece(String.fromCharCode(unit), addedBy: change),
    ]);
    changes[change] = true;
    return '$change replaced "$find" with "$replacement"';
  }

  String _personEdits() {
    final shown = _shownIndices();
    // Only a box that is shown is edited.
    if (shown.isEmpty || page.elementById('b') == null) return '';
    // Letters of one paragraph deleted, or none; new letters put where they
    // were, or between two shown pieces.
    final at = random.nextInt(shown.length + 1);
    var deleted = 0;
    while (deleted < 4 &&
        at + deleted < shown.length &&
        !pieces[shown[at + deleted]].isBreak &&
        random.nextBool()) {
      deleted++;
    }
    final before = at == 0 ? null : pieces[shown[at - 1]];
    final after = at + deleted < shown.length
        ? pieces[shown[at + deleted]]
        : null;
    // A new paragraph only between letters, so that which beginning is new
    // is plain from the text.
    final lines =
        before != null && !before.isBreak && after != null && !after.isBreak;
    final added = _text(4, lines: lines);
    if (deleted == 0 && added.isEmpty) return '';
    final removed = <String>[
      for (var k = at; k < at + deleted; k++) pieces[shown[k]].letter!,
    ].join();
    final newPieces = <_Piece>[
      for (final unit in added.runes)
        unit == 0x0A ? _Piece(null) : _Piece(String.fromCharCode(unit)),
    ];
    if (deleted > 0) {
      // What was hidden strictly inside what was deleted goes with it; what
      // is added takes its place.
      final first = shown[at];
      final last = shown[at + deleted - 1];
      pieces
        ..removeRange(first, last + 1)
        ..insertAll(first, newPieces);
    } else {
      // Put just after the piece shown before — the box's first paragraph's
      // beginning, at the very start — ahead of anything hidden.
      final index = at == 0 ? _firstShown() + 1 : shown[at - 1] + 1;
      pieces.insertAll(index, newPieces);
    }
    final box = page.elementById('b')! as TextElement;
    // Saved, as the app saves after each pause in typing: the edits after
    // it build on what the save carried in. Edits carried in together may
    // put what was typed on the other side of what is hidden next to it.
    page = page.withElementReplaced(
      box.copyWith(
        blocks: <TextBlock>[
          for (final paragraph in _modelParagraphs())
            TextBlock.plain(paragraph),
        ],
      ),
    );
    page.encode();
    // Emptied of all it shows, it is no longer shown once written: as the
    // app shows it read again.
    if (page.settled.elementById('b') == null) page = page.settled;
    return 'the person replaced "$removed" with "$added" at $at';
  }

  String _switches() {
    if (changes.isEmpty) return '';
    final change = changes.keys.elementAt(random.nextInt(changes.length));
    final on = !changes[change]!;
    page = page.withAgentChangeSwitched(change, on: on);
    changes[change] = on;
    return '$change switched ${on ? 'on' : 'off'}';
  }

  String _letsGo() {
    if (changes.isEmpty) return '';
    final change = changes.keys.elementAt(random.nextInt(changes.length));
    final on = changes[change]!;
    page = page.withAgentChangeLetGo(change);
    bool goes(_Piece piece) =>
        on ? piece.hiddenBy.contains(change) : piece.addedBy == change;
    final left = <_Piece>[];
    var anyBreak = false;
    for (final piece in pieces) {
      if (goes(piece) && (!piece.isBreak || anyBreak)) continue;
      final kept = _Piece.copy(piece)..hiddenBy.remove(change);
      if (kept.addedBy == change) kept.addedBy = null;
      if (kept.isBreak) anyBreak = true;
      left.add(kept);
    }
    pieces = left;
    changes.remove(change);
    return '$change let go of, ${on ? 'kept' : 'removed'}';
  }
}
