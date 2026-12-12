/// Text as it is stored where an agent has changed it: what each change
/// added and what it hid, marked where it is (ADR 59) — what of it is shown,
/// and how the person's edits of what is shown are carried into it.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../util/json_read.dart';
import 'rich_text.dart';

/// Which change added something, and which hid it.
@immutable
final class ChangeMarks {
  const ChangeMarks({this.addedBy, this.hiddenBy = const <String>[]});

  /// Unmarked: the person's, or a change's that was kept.
  static const ChangeMarks none = ChangeMarks();

  /// The change that added it, or null for what no change added.
  final String? addedBy;

  /// The changes that hid it.
  final List<String> hiddenBy;

  bool get isEmpty => addedBy == null && hiddenBy.isEmpty;

  /// Whether it is shown while the changes [off] are switched off: added by
  /// no change or one that is on, and hidden by none that is on. A change
  /// that is not known — its record lost — counts as on, as kept.
  bool shownWith(Set<String> off) =>
      (addedBy == null || !off.contains(addedBy)) &&
      hiddenBy.every(off.contains);

  /// Whether [change] marks it either way.
  bool names(String change) => addedBy == change || hiddenBy.contains(change);

  /// These marks, hidden by [change] too.
  ChangeMarks hiddenAlsoBy(String change) => hiddenBy.contains(change)
      ? this
      : ChangeMarks(addedBy: addedBy, hiddenBy: <String>[...hiddenBy, change]);

  /// These marks without [change], as it is let go of: kept or removed.
  ChangeMarks without(String change) => !names(change)
      ? this
      : ChangeMarks(
          addedBy: addedBy == change ? null : addedBy,
          hiddenBy: <String>[
            for (final other in hiddenBy)
              if (other != change) other,
          ],
        );

  /// The marks' fields, for the JSON of what they mark.
  Map<String, Object?> toJson() => <String, Object?>{
    if (addedBy != null) 'addedBy': addedBy,
    if (hiddenBy.isNotEmpty) 'hiddenBy': hiddenBy,
  };

  /// The marks of what [json] is the JSON of.
  static ChangeMarks fromJson(Map<String, Object?> json) {
    final added = readStringOrNull(json, 'addedBy');
    final hidden = readStringList(json, 'hiddenBy');
    if (added == null && hidden.isEmpty) return none;
    return ChangeMarks(addedBy: added, hiddenBy: hidden);
  }

  @override
  bool operator ==(Object other) =>
      other is ChangeMarks &&
      other.addedBy == addedBy &&
      _sameList(other.hiddenBy, hiddenBy);

  @override
  int get hashCode => Object.hash(addedBy, Object.hashAll(hiddenBy));

  @override
  String toString() => isEmpty
      ? 'unmarked'
      : <String>[
          if (addedBy != null) '+$addedBy',
          for (final change in hiddenBy) '-$change',
        ].join(' ');
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A run of text as it is stored, with its marks.
@immutable
final class MarkedRun {
  const MarkedRun(this.run, [this.marks = ChangeMarks.none]);

  final TextRun run;
  final ChangeMarks marks;

  Map<String, Object?> toJson() => <String, Object?>{
    ...run.toJson(),
    ...marks.toJson(),
  };

  static MarkedRun fromJson(Map<String, Object?> json) =>
      MarkedRun(TextRun.fromJson(json), ChangeMarks.fromJson(json));

  @override
  bool operator ==(Object other) =>
      other is MarkedRun && other.run == run && other.marks == marks;

  @override
  int get hashCode => Object.hash(run, marks);

  @override
  String toString() => marks.isEmpty ? '$run' : '$run[$marks]';
}

/// A paragraph as it is stored: how it is laid out ([block], whose runs are
/// not read), its marks — what added the paragraph, and what hid where it
/// begins, joining it to the one before — and its runs, with theirs.
@immutable
final class MarkedBlock {
  MarkedBlock(
    TextBlock block, {
    this.marks = ChangeMarks.none,
    this.runs = const <MarkedRun>[],
  }) : block = block.runs.isEmpty ? block : block.copyWith(runs: const []);

  /// [block], every run and the paragraph itself marked [marks].
  factory MarkedBlock.marked(TextBlock block, ChangeMarks marks) => MarkedBlock(
    block,
    marks: marks,
    runs: <MarkedRun>[for (final run in block.runs) MarkedRun(run, marks)],
  );

  /// How the paragraph is laid out; its runs are [runs].
  final TextBlock block;
  final ChangeMarks marks;
  final List<MarkedRun> runs;

  Map<String, Object?> toJson() {
    final json = block.toJson();
    if (block.embed == null) {
      json['runs'] = <Object?>[for (final run in runs) run.toJson()];
    }
    return <String, Object?>{...json, ...marks.toJson()};
  }

  static MarkedBlock fromJson(Map<String, Object?> json) => MarkedBlock(
    TextBlock.fromJson(json),
    marks: ChangeMarks.fromJson(json),
    runs: json['embed'] is Map
        ? const <MarkedRun>[]
        : <MarkedRun>[
            for (final run in readObjectList(json, 'runs'))
              MarkedRun.fromJson(run),
          ],
  );

  /// Whether any of it is marked.
  bool get isMarked => !marks.isEmpty || runs.any((run) => !run.marks.isEmpty);

  @override
  bool operator ==(Object other) {
    if (other is! MarkedBlock ||
        other.block != block ||
        other.marks != marks ||
        other.runs.length != runs.length) {
      return false;
    }
    for (var i = 0; i < runs.length; i++) {
      if (other.runs[i] != runs[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(block, marks, Object.hashAll(runs));

  @override
  String toString() => 'MarkedBlock(${block.kind.name}[$marks], $runs)';
}

/// Where, in one paragraph of what a box shows, agents added text, and
/// where they hid it: as offsets into the paragraph's text, a formula as
/// long as its source.
@immutable
final class ShownMarks {
  const ShownMarks({
    this.added = const <AddedSpan>[],
    this.hidden = const <HiddenSpot>[],
  });

  static const ShownMarks none = ShownMarks();

  final List<AddedSpan> added;
  final List<HiddenSpot> hidden;

  bool get isEmpty => added.isEmpty && hidden.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is ShownMarks &&
      _same(other.added, added) &&
      _same(other.hidden, hidden);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(added), Object.hashAll(hidden));

  static bool _same<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Text from [start] to [end] of a paragraph, added by [change].
@immutable
final class AddedSpan {
  const AddedSpan(this.start, this.end, this.change);

  final int start;
  final int end;
  final String change;

  @override
  bool operator ==(Object other) =>
      other is AddedSpan &&
      other.start == start &&
      other.end == end &&
      other.change == change;

  @override
  int get hashCode => Object.hash(start, end, change);

  @override
  String toString() => 'AddedSpan($start, $end, $change)';
}

/// [text], hidden by [change], where it was: before offset [at] of a
/// paragraph. A paragraph's beginning hidden is a new line.
@immutable
final class HiddenSpot {
  const HiddenSpot(this.at, this.text, this.change);

  final int at;
  final String text;
  final String change;

  @override
  bool operator ==(Object other) =>
      other is HiddenSpot &&
      other.at == at &&
      other.text == text &&
      other.change == change;

  @override
  int get hashCode => Object.hash(at, text, change);

  @override
  String toString() => 'HiddenSpot($at, "$text", $change)';
}

/// The paragraphs of a text box as it is stored, with what agents changed
/// marked in them: what is shown of them, and how an edit of what is shown
/// is carried into them.
abstract final class MarkedText {
  /// [blocks], unmarked: the person's.
  static List<MarkedBlock> of(List<TextBlock> blocks) => <MarkedBlock>[
    for (final block in blocks) MarkedBlock.marked(block, ChangeMarks.none),
  ];

  /// What of [stored] is shown while the changes [off] are off.
  static List<TextBlock> shown(List<MarkedBlock> stored, Set<String> off) {
    final tokens = _tokensOf(stored);
    final shown = _shown(tokens, off);
    return _blocksOf(<_Token>[
      for (var i = 0; i < tokens.length; i++)
        if (shown[i]) tokens[i].unmarked,
    ]);
  }

  /// Whether anything of [stored] is shown while the changes [off] are off:
  /// a letter, a formula or a picture. A box with nothing to show is not
  /// shown at all, so that it is neither taken for empty nor removed.
  static bool showsAnything(List<MarkedBlock> stored, Set<String> off) {
    final tokens = _tokensOf(stored);
    final shown = _shown(tokens, off);
    for (var i = 0; i < tokens.length; i++) {
      if (!shown[i]) continue;
      final token = tokens[i];
      if (!token.isBreak || token.props!.embed != null) return true;
    }
    return false;
  }

  /// [stored] with what is shown of it while [off] are off edited to
  /// [edited]: what was kept keeps its marks, and takes the layout and
  /// formatting it has now; what was deleted is gone, and with it what was
  /// hidden strictly inside it; what was added is the person's, unmarked,
  /// put before whatever was hidden where it was put.
  ///
  /// What is shown of the result is [edited], whatever [edited] is.
  static List<MarkedBlock> edited(
    List<MarkedBlock> stored,
    Set<String> off,
    List<TextBlock> edited,
  ) {
    final tokens = _tokensOf(stored);
    final shown = _shown(tokens, off);
    final visible = <int>[
      for (var i = 0; i < tokens.length; i++)
        if (shown[i]) i,
    ];
    final wanted = _tokensOf(MarkedText.of(edited));
    final steps = _diff(
      <Object>[for (final i in visible) tokens[i].key],
      <Object>[for (final token in wanted) token.key],
    );
    final out = <_Token>[];
    var next = 0;
    var lastDeleted = false;

    /// The hidden tokens before stored token [upTo], unless they lie
    /// strictly inside what was deleted.
    void gap(int upTo, {required bool dropped}) {
      for (; next < upTo; next++) {
        if (!dropped) out.add(tokens[next]);
      }
    }

    for (final step in steps.steps) {
      switch (step) {
        case _Keep(:final from, :final to):
          final at = visible[from];
          gap(at, dropped: false);
          out.add(tokens[at].takingFrom(wanted[to]));
          next = at + 1;
          lastDeleted = false;
        case _Delete(:final from):
          final at = visible[from];
          gap(at, dropped: lastDeleted && steps.exact);
          next = at + 1;
          lastDeleted = true;
        case _Insert(:final to):
          out.add(wanted[to]);
      }
    }
    gap(tokens.length, dropped: false);
    return _markedBlocksOf(out);
  }

  /// For each paragraph shown of [stored] while [off] are off, where agents
  /// added text in it, and where they hid text — hidden by a change that
  /// is on; what a change that is off added is not shown as hidden.
  static List<ShownMarks> shownMarks(
    List<MarkedBlock> stored,
    Set<String> off,
  ) {
    final tokens = _tokensOf(stored);
    final shown = _shown(tokens, off);
    final marks = <ShownMarks>[];
    var added = <AddedSpan>[];
    var hidden = <HiddenSpot>[];
    var at = 0;
    var any = false;
    final hiding = StringBuffer();
    String? hidingBy;

    void endHiding() {
      final by = hidingBy;
      if (by != null && hiding.isNotEmpty) {
        hidden.add(HiddenSpot(at, hiding.toString(), by));
      }
      hiding.clear();
      hidingBy = null;
    }

    void endBlock() {
      endHiding();
      if (any) marks.add(ShownMarks(added: added, hidden: hidden));
      added = <AddedSpan>[];
      hidden = <HiddenSpot>[];
      at = 0;
    }

    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      if (!shown[i]) {
        // Hidden by a change that is on, rather than added by one off.
        final by = token.marks.hiddenBy.where((c) => !off.contains(c));
        if (by.isEmpty) continue;
        if (hidingBy != null && hidingBy != by.first) endHiding();
        hidingBy = by.first;
        hiding.write(_findableOf(token));
        continue;
      }
      if (token.isBreak) {
        if (any) endBlock();
        any = true;
        continue;
      }
      endHiding();
      final length = token.isFormula ? token.run!.text.length : 1;
      final by = token.marks.addedBy;
      if (by != null) {
        final last = added.isEmpty ? null : added.last;
        if (last != null && last.change == by && last.end == at) {
          added[added.length - 1] = AddedSpan(last.start, at + length, by);
        } else {
          added.add(AddedSpan(at, at + length, by));
        }
      }
      at += length;
    }
    endBlock();
    return marks;
  }

  /// [token] as an agent finds it written: a paragraph's beginning as a
  /// new line, a formula as its source between dollars.
  static String _findableOf(_Token token) => token.isBreak
      ? '\n'
      : token.isFormula
      ? r'$' + token.run!.text + r'$'
      : String.fromCharCode(token.unit);

  /// [blocks], every paragraph and run of them marked [marks].
  static List<MarkedBlock> marked(List<TextBlock> blocks, ChangeMarks marks) =>
      <MarkedBlock>[
        for (final block in blocks) MarkedBlock.marked(block, marks),
      ];

  /// [stored] with all of it hidden by [change] too.
  static List<MarkedBlock> hiddenBy(List<MarkedBlock> stored, String change) =>
      _markedBlocksOf(<_Token>[
        for (final token in _tokensOf(stored))
          token._withMarks(token.marks.hiddenAlsoBy(change)),
      ]);

  /// What is shown of [stored] while [off] are off, as an agent finds text
  /// in it: paragraphs apart by a new line, formulas as `$…$`; and for each
  /// of its characters, the token it is part of.
  static ({String text, List<int> owners}) _findable(
    List<_Token> tokens,
    List<bool> shown,
  ) {
    final text = StringBuffer();
    final owners = <int>[];
    var first = true;
    for (var i = 0; i < tokens.length; i++) {
      if (!shown[i]) continue;
      final token = tokens[i];
      final String part;
      if (token.isBreak) {
        part = first ? '' : '\n';
        first = false;
      } else if (token.isFormula) {
        part = '\$${token.run!.text}\$';
      } else {
        part = String.fromCharCode(token.unit);
      }
      text.write(part);
      for (var k = 0; k < part.length; k++) {
        owners.add(i);
      }
    }
    return (text: text.toString(), owners: owners);
  }

  /// What is shown of [stored] while [off] are off, as an agent finds text
  /// in it: paragraphs apart by a new line, formulas as `$…$`.
  static String findableText(List<MarkedBlock> stored, Set<String> off) {
    final tokens = _tokensOf(stored);
    return _findable(tokens, _shown(tokens, off)).text;
  }

  /// How many times [find] is in what is shown of [stored], whole
  /// formulas and all.
  static int count(List<MarkedBlock> stored, Set<String> off, String find) =>
      _places(stored, off, find).length;

  /// Where [find] is in what is shown of [stored]: the first and last
  /// token of each place, not cutting a formula in two.
  static List<(int, int)> _places(
    List<MarkedBlock> stored,
    Set<String> off,
    String find,
  ) {
    if (find.isEmpty) return const <(int, int)>[];
    final tokens = _tokensOf(stored);
    final (:text, :owners) = _findable(tokens, _shown(tokens, off));
    final places = <(int, int)>[];
    for (
      var at = text.indexOf(find);
      at >= 0;
      at = text.indexOf(find, at + 1)
    ) {
      final end = at + find.length;
      final first = owners[at];
      final last = owners[end - 1];
      final cutsFirst = at > 0 && owners[at - 1] == first;
      final cutsLast = end < owners.length && owners[end] == last;
      if (cutsFirst || cutsLast) continue;
      places.add((first, last));
    }
    return places;
  }

  /// [stored] with the one place [find] is shown hidden by [change], and
  /// [replacement] — its own text, paragraphs apart by a new line, formulas
  /// as `$…$` — added by it just after: formatted as the first letter
  /// hidden was, in paragraphs laid out as the one [find] began in.
  ///
  /// [find] must be shown once in [stored], as [count] counts it.
  static List<MarkedBlock> replaced(
    List<MarkedBlock> stored,
    Set<String> off,
    String find,
    String replacement,
    String change,
  ) {
    final places = _places(stored, off, find);
    if (places.length != 1) {
      throw StateError('"$find" is shown ${places.length} times, not once');
    }
    final (first, last) = places.single;
    final tokens = _tokensOf(stored);
    final shown = _shown(tokens, off);
    TextMarks? letterMarks;
    TextBlock layout = const TextBlock();
    for (var i = 0; i <= last; i++) {
      final token = tokens[i];
      if (token.isBreak && shown[i] && i <= first) layout = token.props!;
      if (i >= first && letterMarks == null && token.textMarks != null) {
        letterMarks = token.textMarks;
      }
    }
    final added = ChangeMarks(addedBy: change);
    return _markedBlocksOf(<_Token>[
      for (var i = 0; i < first; i++) tokens[i],
      for (var i = first; i <= last; i++)
        shown[i]
            ? tokens[i]._withMarks(tokens[i].marks.hiddenAlsoBy(change))
            : tokens[i],
      ..._parsed(
        replacement,
        letters: letterMarks ?? TextMarks.none,
        layout: layout.embed == null ? layout : const TextBlock(),
        marks: added,
      ),
      for (var i = last + 1; i < tokens.length; i++) tokens[i],
    ]);
  }

  /// [stored] with [blocks] added by [change] after the paragraph [after]
  /// is shown in — or after everything, for null.
  ///
  /// [after], if given, must be shown once in [stored].
  static List<MarkedBlock> withParagraphs(
    List<MarkedBlock> stored,
    Set<String> off,
    List<TextBlock> blocks, {
    required String change,
    String? after,
  }) {
    final tokens = _tokensOf(stored);
    var at = tokens.length;
    if (after != null) {
      final places = _places(stored, off, after);
      if (places.length != 1) {
        throw StateError('"$after" is shown ${places.length} times, not once');
      }
      final shown = _shown(tokens, off);
      // Before the next paragraph shown after it.
      at = places.single.$2 + 1;
      while (at < tokens.length && !(tokens[at].isBreak && shown[at])) {
        at++;
      }
    }
    return _markedBlocksOf(<_Token>[
      ...tokens.take(at),
      ..._tokensOf(marked(blocks, ChangeMarks(addedBy: change))),
      ...tokens.skip(at),
    ]);
  }

  /// The tokens of [text], as an agent writes it: paragraphs apart by a
  /// new line, laid out as [layout]; formulas as `$…$`; letters formatted
  /// [letters]; all of it marked [marks].
  static List<_Token> _parsed(
    String text, {
    required TextMarks letters,
    required TextBlock layout,
    required ChangeMarks marks,
  }) {
    final tokens = <_Token>[];
    var i = 0;
    while (i < text.length) {
      final unit = text.codeUnitAt(i);
      if (unit == 0x0A) {
        tokens.add(_Token.paragraph(layout.copyWith(runs: const []), marks));
        i++;
        continue;
      }
      if (unit == 0x24) {
        final end = text.indexOf(r'$', i + 1);
        if (end > i + 1) {
          tokens.add(
            _Token.formula(
              TextRun.math(text.substring(i + 1, end), MathMode.latex),
              marks,
            ),
          );
          i = end + 1;
          continue;
        }
      }
      tokens.add(_Token.letter(unit, letters, marks));
      i++;
    }
    return tokens;
  }

  /// [stored] with [change] let go of: what [goes] says goes — by its
  /// marks — gone, and [change] taken off the marks of the rest. A
  /// paragraph's beginning that goes stays, unmarked, where what follows
  /// it would have no paragraph of text to join.
  static List<MarkedBlock> lettingGo(
    List<MarkedBlock> stored,
    String change, {
    required bool Function(ChangeMarks marks) goes,
  }) {
    final tokens = _tokensOf(stored);
    final out = <_Token>[];
    var lastIsText = false;
    for (final token in tokens) {
      final marks = token.marks.without(change);
      if (token.isBreak) {
        if (goes(token.marks) && lastIsText) continue;
        out.add(token._withMarks(marks));
        lastIsText = token.props!.embed == null;
        continue;
      }
      if (goes(token.marks)) continue;
      out.add(token._withMarks(marks));
    }
    // A paragraph kept only to hold what went is not kept.
    final blocks = _markedBlocksOf(out);
    return blocks.every(
          (block) => block.block.embed == null && block.runs.isEmpty,
        )
        ? const <MarkedBlock>[]
        : blocks;
  }

  /// Every token of [blocks], in order: each paragraph's beginning, then
  /// its letters and formulas.
  static List<_Token> _tokensOf(List<MarkedBlock> blocks) {
    final cached = _tokens[blocks];
    if (cached != null) return cached;
    final tokens = <_Token>[];
    for (final block in blocks) {
      tokens.add(_Token.paragraph(block.block, block.marks));
      for (final run in block.runs) {
        if (run.run.isMath) {
          tokens.add(_Token.formula(run.run, run.marks));
        } else {
          final text = run.run.text;
          for (var i = 0; i < text.length; i++) {
            tokens.add(
              _Token.letter(text.codeUnitAt(i), run.run.marks, run.marks),
            );
          }
        }
      }
    }
    return _tokens[blocks] = tokens;
  }

  static final Expando<List<_Token>> _tokens = Expando<List<_Token>>();

  /// Which of [tokens] are shown while [off] are off.
  ///
  /// A paragraph's beginning that is hidden joins what follows it to the
  /// paragraph before — unless there is none, or the one before is a
  /// picture: then it begins a paragraph still, if anything of it shows.
  static List<bool> _shown(List<_Token> tokens, Set<String> off) {
    final shown = List<bool>.filled(tokens.length, false);
    var anyBlock = false;
    var lastIsText = false;
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      var visible = token.marks.shownWith(off);
      if (token.isBreak) {
        if (!visible && (!anyBlock || !lastIsText)) {
          // Needed to hold what of it shows, if anything does.
          for (var j = i + 1; j < tokens.length && !tokens[j].isBreak; j++) {
            if (tokens[j].marks.shownWith(off)) {
              visible = true;
              break;
            }
          }
        }
        if (visible) {
          anyBlock = true;
          lastIsText = token.props!.embed == null;
        }
      }
      shown[i] = visible;
    }
    return shown;
  }

  /// The paragraphs [tokens] make, unmarked.
  static List<TextBlock> _blocksOf(List<_Token> tokens) => <TextBlock>[
    for (final block in _markedBlocksOf(tokens))
      block.block.copyWith(
        runs: <TextRun>[for (final run in block.runs) run.run],
      ),
  ];

  /// The paragraphs [tokens] make, the letters of each run together as
  /// long as they are formatted and marked alike.
  static List<MarkedBlock> _markedBlocksOf(List<_Token> tokens) {
    final blocks = <MarkedBlock>[];
    TextBlock? props;
    var marks = ChangeMarks.none;
    var runs = <MarkedRun>[];
    final letters = StringBuffer();
    TextMarks? letterMarks;
    var letterChange = ChangeMarks.none;

    void endLetters() {
      if (letters.isEmpty) return;
      runs.add(
        MarkedRun(TextRun(letters.toString(), letterMarks!), letterChange),
      );
      letters.clear();
    }

    void endBlock() {
      endLetters();
      if (props case final props?) {
        blocks.add(MarkedBlock(props, marks: marks, runs: runs));
      }
      runs = <MarkedRun>[];
    }

    for (final token in tokens) {
      if (token.isBreak) {
        endBlock();
        props = token.props;
        marks = token.marks;
        continue;
      }
      // Text needs a paragraph to be in: after a picture, or before any
      // paragraph, it begins one.
      if (props?.embed != null || props == null) {
        endBlock();
        final after = props;
        props = after == null || after.embed != null
            ? const TextBlock()
            : after;
        marks = ChangeMarks.none;
      }
      if (token.isFormula) {
        endLetters();
        runs.add(MarkedRun(token.run!, token.marks));
        continue;
      }
      if (letters.isNotEmpty &&
          (token.textMarks != letterMarks || token.marks != letterChange)) {
        endLetters();
      }
      letterMarks = token.textMarks;
      letterChange = token.marks;
      letters.writeCharCode(token.unit);
    }
    endBlock();
    return blocks;
  }
}

/// One step through a text box: the beginning of a paragraph, a letter (a
/// UTF-16 unit) or a formula, with its marks.
@immutable
final class _Token {
  const _Token.paragraph(TextBlock this.props, this.marks)
    : unit = -1,
      run = null,
      textMarks = null;

  const _Token.letter(this.unit, TextMarks this.textMarks, this.marks)
    : props = null,
      run = null;

  const _Token.formula(TextRun this.run, this.marks)
    : unit = -1,
      props = null,
      textMarks = null;

  final TextBlock? props;
  final int unit;
  final TextRun? run;
  final TextMarks? textMarks;
  final ChangeMarks marks;

  bool get isBreak => props != null;
  bool get isFormula => run != null;

  /// What it is compared by, between what was shown and what is now: a
  /// paragraph by its picture, if it has one, its layout taken from what is
  /// now; a letter by itself, its formatting too; a formula by its source.
  Object get key => switch (this) {
    _Token(props: final props?) => _ParagraphKey(props.embed),
    _Token(run: final run?) => _FormulaKey(run.text, run.math, run.imported),
    _ => unit,
  };

  /// This token without marks.
  _Token get unmarked => marks.isEmpty ? this : _withMarks(ChangeMarks.none);

  /// This token as [now] has it — laid out or formatted as it is now — with
  /// this one's marks.
  _Token takingFrom(_Token now) => now._withMarks(marks);

  _Token _withMarks(ChangeMarks marks) => switch (this) {
    _Token(props: final props?) => _Token.paragraph(props, marks),
    _Token(run: final run?) => _Token.formula(run, marks),
    _ => _Token.letter(unit, textMarks!, marks),
  };

  @override
  String toString() => switch (this) {
    _Token(props: final _?) => '¶[$marks]',
    _Token(run: final run?) => '\$${run.text}\$[$marks]',
    _ => '${String.fromCharCode(unit)}[$marks]',
  };
}

@immutable
final class _ParagraphKey {
  const _ParagraphKey(this.embed);

  final BlockEmbed? embed;

  @override
  bool operator ==(Object other) =>
      other is _ParagraphKey && other.embed == embed;

  @override
  int get hashCode => embed.hashCode;
}

@immutable
final class _FormulaKey {
  const _FormulaKey(this.text, this.math, this.imported);

  final String text;
  final MathMode? math;
  final bool imported;

  @override
  bool operator ==(Object other) =>
      other is _FormulaKey &&
      other.text == text &&
      other.math == math &&
      other.imported == imported;

  @override
  int get hashCode => Object.hash(text, math, imported);
}

/// A step from what was shown to what is now.
sealed class _Step {
  const _Step();
}

/// The shown token [from] is still there, as [to].
final class _Keep extends _Step {
  const _Keep(this.from, this.to);

  final int from;
  final int to;
}

/// The shown token [from] was deleted.
final class _Delete extends _Step {
  const _Delete(this.from);

  final int from;
}

/// The token [to] was added.
final class _Insert extends _Step {
  const _Insert(this.to);

  final int to;
}

/// The steps from [a] to [b], and whether they are the fewest there are —
/// rather than, for an edit too large to work out, everything between what
/// is the same at either end deleted and added again.
typedef _Steps = ({List<_Step> steps, bool exact});

/// How large a table the fewest steps are worked out in, at most: past it,
/// an edit counts as too large to work out.
const int _mostCells = 4000000;

/// The fewest steps from [a] to [b], what is the same at either end kept
/// first, and the rest found through the longest sequence the two have in
/// common.
_Steps _diff(List<Object> a, List<Object> b) {
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  var endA = a.length;
  var endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }
  final steps = <_Step>[for (var i = 0; i < start; i++) _Keep(i, i)];
  final n = endA - start;
  final m = endB - start;
  final exact = (n + 1) * (m + 1) <= _mostCells;
  if (!exact) {
    steps
      ..addAll(<_Step>[for (var i = start; i < endA; i++) _Delete(i)])
      ..addAll(<_Step>[for (var j = start; j < endB; j++) _Insert(j)]);
  } else {
    // common[i][j]: how long the longest sequence in common is between
    // what follows a's i-th and b's j-th of the middle.
    final width = m + 1;
    final common = Uint32List((n + 1) * width);
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        common[i * width + j] = a[start + i] == b[start + j]
            ? common[(i + 1) * width + j + 1] + 1
            : math.max(common[(i + 1) * width + j], common[i * width + j + 1]);
      }
    }
    var i = 0;
    var j = 0;
    while (i < n && j < m) {
      if (a[start + i] == b[start + j]) {
        steps.add(_Keep(start + i, start + j));
        i++;
        j++;
      } else if (common[(i + 1) * width + j] >= common[i * width + j + 1]) {
        steps.add(_Delete(start + i));
        i++;
      } else {
        steps.add(_Insert(start + j));
        j++;
      }
    }
    for (; i < n; i++) {
      steps.add(_Delete(start + i));
    }
    for (; j < m; j++) {
      steps.add(_Insert(start + j));
    }
  }
  for (var k = 0; k < a.length - endA; k++) {
    steps.add(_Keep(endA + k, endB + k));
  }
  return (steps: steps, exact: exact);
}
