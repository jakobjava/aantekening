/// What agents changed on a page (ADR 59): each change, and what it added
/// and hid, stored beside what is shown — so that what reads a page reads
/// what is shown, and what is hidden is kept to be shown again.
library;

import 'package:meta/meta.dart';

import '../util/json_read.dart';
import 'elements.dart';
import 'marked_text.dart';
import 'rich_text.dart';

/// A change an agent made to a page: who made it, when, why, and whether
/// it is on — shown — or switched off.
@immutable
final class AgentChange {
  const AgentChange({
    required this.id,
    required this.by,
    required this.at,
    this.why = '',
    this.on = true,
  });

  final String id;

  /// The agent, as it names itself: `Claude Code`.
  final String by;

  /// When, in milliseconds since the Unix epoch.
  final int at;

  /// What it did, in the agent's words.
  final String why;
  final bool on;

  AgentChange switched({required bool on}) =>
      AgentChange(id: id, by: by, at: at, why: why, on: on);

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'by': by,
    'at': at,
    if (why.isNotEmpty) 'why': why,
    'on': on,
  };

  static AgentChange fromJson(Map<String, Object?> json) => AgentChange(
    id: readString(json, 'id'),
    by: readString(json, 'by'),
    at: readInt(json, 'at'),
    why: readString(json, 'why'),
    on: readBool(json, 'on', true),
  );

  @override
  bool operator ==(Object other) =>
      other is AgentChange &&
      other.id == id &&
      other.by == by &&
      other.at == at &&
      other.why == why &&
      other.on == on;

  @override
  int get hashCode => Object.hash(id, by, at, why, on);

  @override
  String toString() => 'AgentChange($id by $by${on ? '' : ', off'})';
}

/// What agents changed on a page, beside what is shown of it: the changes,
/// the text of each box they changed as it is stored, the marks of each
/// element they added or hid, and the elements not shown.
@immutable
final class AgentLayer {
  const AgentLayer._({
    required this.changes,
    required this.texts,
    required this.marks,
    required this.hidden,
    required this.shownTexts,
    required this.boxes,
  });

  final List<AgentChange> changes;

  /// The text of each box agents changed, as it is stored, by the box's id.
  final Map<String, List<MarkedBlock>> texts;

  /// The marks of each element, other than a text box, that an agent added
  /// or hid, by its id. A text box's marks are in its text.
  final Map<String, ChangeMarks> marks;

  /// The elements not shown: hidden by a change that is on, added by one
  /// that is off, or with nothing of their text to show.
  final List<NoteElement> hidden;

  /// What was shown of each of [texts] when it was last worked out, to
  /// tell whether it has been edited since.
  final Map<String, List<TextBlock>> shownTexts;

  /// Each of [texts] shown, as it was when it was last worked out: what is
  /// left of one the person deleted is kept, hidden, as this.
  final Map<String, TextElement> boxes;

  /// The pictures and files what is not shown names, which it may name
  /// again: in the elements hidden, and in what is hidden of the text of
  /// boxes.
  Set<String> get assetIds => <String>{
    for (final element in hidden) ...element.assetIds,
    for (final text in texts.values)
      for (final block in text)
        if (block.block.embed case final embed? when embed.assetId.isNotEmpty)
          embed.assetId,
  };

  /// The changes that are off.
  Set<String> get off => <String>{
    for (final change in changes)
      if (!change.on) change.id,
  };

  AgentChange? change(String id) {
    for (final change in changes) {
      if (change.id == id) return change;
    }
    return null;
  }

  /// The elements [stored] — all of a page's, shown or not — split into
  /// those shown and this layer of [changes], [texts] and [marks]; or null
  /// for a page no agent has changed.
  static (List<NoteElement>, AgentLayer?) split(
    List<NoteElement> stored, {
    required List<AgentChange> changes,
    required Map<String, List<MarkedBlock>> texts,
    required Map<String, ChangeMarks> marks,
  }) {
    // Nothing stays marked that no record is kept of, nor is anything kept
    // of a box whose text is all the person's.
    final kept = <String, List<MarkedBlock>>{
      for (final MapEntry(:key, :value) in texts.entries)
        if (value.any((block) => block.isMarked)) key: value,
    };
    final marked = <String, ChangeMarks>{
      for (final MapEntry(:key, :value) in marks.entries)
        if (!value.isEmpty) key: value,
    };
    if (changes.isEmpty && kept.isEmpty && marked.isEmpty) {
      return (
        <NoteElement>[
          for (final element in stored)
            if (texts[element.id] case final text? when element is TextElement)
              element.copyWith(blocks: MarkedText.shown(text, const {}))
            else
              element,
        ],
        null,
      );
    }
    final off = <String>{
      for (final change in changes)
        if (!change.on) change.id,
    };
    final shown = <NoteElement>[];
    final hidden = <NoteElement>[];
    final shownTexts = <String, List<TextBlock>>{};
    final boxes = <String, TextElement>{};
    for (final element in stored) {
      final text = kept[element.id];
      if (element is TextElement && text != null) {
        if (MarkedText.showsAnything(text, off)) {
          final blocks = MarkedText.shown(text, off);
          final box = element.copyWith(blocks: blocks);
          shownTexts[element.id] = blocks;
          boxes[element.id] = box;
          shown.add(box);
        } else {
          hidden.add(element);
        }
      } else if (marked[element.id]?.shownWith(off) ?? true) {
        shown.add(element);
      } else {
        hidden.add(element);
      }
    }
    return (
      shown,
      AgentLayer._(
        changes: changes,
        texts: kept,
        marks: marked,
        hidden: hidden,
        shownTexts: shownTexts,
        boxes: boxes,
      ),
    );
  }

  /// What is shown now — [shown], edited by the person since this layer
  /// was worked out — and this layer, with the edits carried into what is
  /// stored.
  ///
  /// A box the person deleted, or emptied, keeps what an agent hid at its
  /// beginning and end, hidden: what they deleted is gone, but what lies
  /// at either edge of it is not theirs to have deleted, and the change
  /// that hid it can still be undone. A box with nothing left to show is
  /// not shown.
  (List<NoteElement>, AgentLayer) settled(List<NoteElement> shown) {
    final byId = <String, NoteElement>{
      for (final element in shown) element.id: element,
    };
    final hiddenIds = <String>{for (final element in this.hidden) element.id};
    final off = this.off;
    final texts = <String, List<MarkedBlock>>{};
    final shownTexts = <String, List<TextBlock>>{};
    final boxes = <String, TextElement>{};
    final hidden = <NoteElement>[...this.hidden];
    final nowHidden = <String>{};
    var changed = false;
    for (final MapEntry(key: id, value: stored) in this.texts.entries) {
      if (hiddenIds.contains(id)) {
        texts[id] = stored;
        continue;
      }
      final element = byId[id];
      if (element is! TextElement) {
        changed = true;
        // As if emptied to one empty paragraph: its beginning is not what
        // was hidden at the start of it is inside of.
        final left = MarkedText.edited(stored, off, const <TextBlock>[
          TextBlock(),
        ]);
        final box = this.boxes[id];
        if (box != null && left.any((block) => block.isMarked)) {
          texts[id] = left;
          hidden.add(box);
        }
        continue;
      }
      final before = this.shownTexts[id];
      if (before != null &&
          (identical(before, element.blocks) ||
              _sameBlocks(before, element.blocks))) {
        texts[id] = stored;
        shownTexts[id] = element.blocks;
        boxes[id] = element;
        continue;
      }
      changed = true;
      final edited = MarkedText.edited(stored, off, element.blocks);
      // All the person's now: nothing of it kept here.
      if (!edited.any((block) => block.isMarked)) continue;
      texts[id] = edited;
      if (MarkedText.showsAnything(edited, off)) {
        shownTexts[id] = element.blocks;
        boxes[id] = element;
      } else {
        hidden.add(element);
        nowHidden.add(id);
      }
    }
    final marks = <String, ChangeMarks>{
      for (final MapEntry(:key, :value) in this.marks.entries)
        if (byId.containsKey(key) || hiddenIds.contains(key)) key: value,
    };
    if (!changed && marks.length == this.marks.length) return (shown, this);
    return (
      nowHidden.isEmpty
          ? shown
          : <NoteElement>[
              for (final element in shown)
                if (!nowHidden.contains(element.id)) element,
            ],
      AgentLayer._(
        changes: changes,
        texts: texts,
        marks: marks,
        hidden: hidden,
        shownTexts: shownTexts,
        boxes: boxes,
      ),
    );
  }

  /// The element [element] as it is stored, in JSON: its text with its
  /// marks, if agents changed it, and its own marks.
  Map<String, Object?> jsonOf(NoteElement element) {
    final json = element.toJson();
    if (texts[element.id] case final text?) {
      json['blocks'] = <Object?>[for (final block in text) block.toJson()];
    }
    if (marks[element.id] case final marks?) json.addAll(marks.toJson());
    return json;
  }

  /// [shown] and this layer with [change] switched on or off.
  (List<NoteElement>, AgentLayer?) switched(
    List<NoteElement> shown,
    String change, {
    required bool on,
  }) {
    final (settledShown, settled) = this.settled(shown);
    return AgentLayer.split(
      settled._storedElements(settledShown),
      changes: <AgentChange>[
        for (final each in changes)
          each.id == change ? each.switched(on: on) : each,
      ],
      texts: settled.texts,
      marks: settled.marks,
    );
  }

  /// [shown] and this layer with [change] let go of, as it is now: kept —
  /// what it hid gone for good, what it added the person's — if it is on;
  /// removed — what it added gone, what it hid shown — if it is off.
  (List<NoteElement>, AgentLayer?) letGo(
    List<NoteElement> shown,
    String change,
  ) {
    final (settledShown, settled) = this.settled(shown);
    final on = settled.change(change)?.on ?? true;
    bool goes(ChangeMarks marks) =>
        on ? marks.hiddenBy.contains(change) : marks.addedBy == change;
    final elements = <NoteElement>[];
    final texts = <String, List<MarkedBlock>>{};
    for (final element in settled._storedElements(settledShown)) {
      if (settled.texts[element.id] case final text?) {
        final left = MarkedText.lettingGo(text, change, goes: goes);
        if (left.isEmpty) continue;
        texts[element.id] = left;
        elements.add(element);
        continue;
      }
      final marks = settled.marks[element.id];
      if (marks != null && goes(marks)) continue;
      elements.add(element);
    }
    return AgentLayer.split(
      elements,
      changes: <AgentChange>[
        for (final each in changes)
          if (each.id != change) each,
      ],
      texts: texts,
      marks: <String, ChangeMarks>{
        for (final element in elements)
          if (settled.marks[element.id] case final marks?)
            element.id: marks.without(change),
      },
    );
  }

  /// [shown] and this layer with [change] added, and what it made: the
  /// stored text of each box in [texts], the marks of each element in
  /// [marks], and the elements of the page as they are stored now,
  /// [elements].
  static (List<NoteElement>, AgentLayer?) withChange(
    AgentLayer? layer,
    List<NoteElement> elements, {
    required AgentChange change,
    required Map<String, List<MarkedBlock>> texts,
    required Map<String, ChangeMarks> marks,
  }) => AgentLayer.split(
    elements,
    changes: <AgentChange>[...?layer?.changes, change],
    texts: texts,
    marks: marks,
  );

  /// The elements as they are stored, the shown ones first, each text box
  /// agents changed carrying its stored text's shown form as it was.
  List<NoteElement> _storedElements(List<NoteElement> shown) => <NoteElement>[
    ...shown,
    ...hidden,
  ];

  static bool _sameBlocks(List<TextBlock> a, List<TextBlock> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
