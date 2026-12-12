/// An agent's change to a page (ADR 59), made of what it adds and what it
/// hides: text replaced by hiding it and adding the new, paragraphs and
/// elements added, elements hidden.
library;

import 'agent_changes.dart';
import 'elements.dart';
import 'marked_text.dart';
import 'page_document.dart';
import 'rich_text.dart';

/// What an agent asked of a page that cannot be done: text not found, or
/// found more than once, an element not there — in words for the agent.
final class AgentEditFailure implements Exception {
  const AgentEditFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One change of an agent's to [page], made a step at a time and given by
/// [finish]: every step adds, or hides, and marks what it did as [change].
///
/// Each step finds text in what is shown — as it is shown when the change
/// began, and as the steps before have left it.
final class AgentEdit {
  AgentEdit(PageDocument page, this.change) : _page = page.settled {
    final layer = _page.agentLayer;
    _elements = <NoteElement>[..._page.elements, ...?layer?.hidden];
    _shownIds = <String>{for (final element in _page.elements) element.id};
    _texts = <String, List<MarkedBlock>>{...?layer?.texts};
    _marks = <String, ChangeMarks>{...?layer?.marks};
    _off = layer?.off ?? const <String>{};
    if (layer?.change(change.id) != null) {
      throw ArgumentError.value(change.id, 'change', 'is on the page already');
    }
  }

  final PageDocument _page;
  final AgentChange change;
  late final List<NoteElement> _elements;
  late final Set<String> _shownIds;
  late final Map<String, List<MarkedBlock>> _texts;
  late final Map<String, ChangeMarks> _marks;
  late final Set<String> _off;
  bool _changed = false;

  /// The text of [box] as it is stored now.
  List<MarkedBlock> _textOf(TextElement box) =>
      _texts[box.id] ?? MarkedText.of(box.blocks);

  /// The text boxes shown, or the one [elementId] names.
  Iterable<TextElement> _boxes(String? elementId) sync* {
    for (final element in _elements) {
      if (element is! TextElement || !_shownIds.contains(element.id)) {
        continue;
      }
      if (elementId == null || element.id == elementId) yield element;
    }
  }

  /// The one shown text box [text] is shown in once, of those
  /// [elementId] allows.
  TextElement _boxShowing(String text, String? elementId) {
    final boxes = _boxes(elementId).toList();
    if (elementId != null && boxes.isEmpty) {
      throw AgentEditFailure('There is no text box $elementId on the page.');
    }
    TextElement? found;
    var times = 0;
    for (final box in boxes) {
      final count = MarkedText.count(_textOf(box), _off, text);
      if (count > 0) found = box;
      times += count;
    }
    if (times == 0 || found == null) {
      throw AgentEditFailure(
        'The text "$text" is not on the page as it is shown'
        '${elementId == null ? '' : ' in $elementId'}: copy it exactly, '
        r'paragraphs apart by a new line and formulas as $…$.',
      );
    }
    if (times > 1) {
      throw AgentEditFailure(
        'The text "$text" is on the page $times times: give more of the '
        'text around it, so that it is found once.',
      );
    }
    return found;
  }

  /// Hides the text [find], shown once on the page — or once in the box
  /// [elementId] — and adds [replacement] in its place: paragraphs apart by
  /// a new line, formulas as `$…$`. An empty [replacement] only hides.
  void replace(String find, String replacement, {String? elementId}) {
    if (find.isEmpty) {
      throw const AgentEditFailure('The text to replace is empty.');
    }
    final box = _boxShowing(find, elementId);
    _texts[box.id] = MarkedText.replaced(
      _textOf(box),
      _off,
      find,
      replacement,
      change.id,
    );
    _changed = true;
  }

  /// Adds [blocks] after the paragraph [after] is shown in, once on the
  /// page — or at the end of the box [elementId], with no [after].
  void addParagraphs(
    List<TextBlock> blocks, {
    String? after,
    String? elementId,
  }) {
    if (blocks.isEmpty) return;
    final TextElement box;
    if (after != null) {
      box = _boxShowing(after, elementId);
    } else {
      final boxes = elementId == null
          ? const <TextElement>[]
          : _boxes(elementId).toList();
      if (boxes.isEmpty) {
        throw AgentEditFailure(
          elementId == null
              ? 'Say which text box to add to, or after which text.'
              : 'There is no text box $elementId on the page.',
        );
      }
      box = boxes.single;
    }
    _texts[box.id] = MarkedText.withParagraphs(
      _textOf(box),
      _off,
      blocks,
      change: change.id,
      after: after,
    );
    _changed = true;
  }

  /// Adds [element], on top of what is there.
  void addElement(NoteElement element) {
    if (_elements.any((each) => each.id == element.id)) {
      throw AgentEditFailure('An element ${element.id} is on the page.');
    }
    var top = 0;
    for (final each in _elements) {
      if (each.z > top) top = each.z;
    }
    final added = element.withZ(top + 1);
    _elements.add(added);
    _shownIds.add(added.id);
    final marks = ChangeMarks(addedBy: change.id);
    if (added is TextElement) {
      // Marked letter by letter, so that what the person writes in it is
      // theirs, and stays if the change is switched off.
      _texts[added.id] = MarkedText.marked(added.blocks, marks);
    } else {
      _marks[added.id] = marks;
    }
    _changed = true;
  }

  /// Hides the element [elementId], shown on the page.
  void hideElement(String elementId) {
    NoteElement? element;
    for (final each in _elements) {
      if (each.id == elementId && _shownIds.contains(each.id)) element = each;
    }
    if (element == null) {
      throw AgentEditFailure('There is no element $elementId shown.');
    }
    if (element is TextElement) {
      _texts[element.id] = MarkedText.hiddenBy(_textOf(element), change.id);
    } else {
      _marks[element.id] = (_marks[element.id] ?? ChangeMarks.none)
          .hiddenAlsoBy(change.id);
    }
    _shownIds.remove(element.id);
    _changed = true;
  }

  /// The page with the change made, one edit on; the page as it was, if
  /// nothing was done.
  PageDocument finish() {
    if (!_changed) return _page;
    final (shown, layer) = AgentLayer.withChange(
      _page.agentLayer,
      _elements,
      change: change,
      texts: _texts,
      marks: _marks,
    );
    return PageDocument(
      id: _page.id,
      revision: _page.revision + 1,
      canvas: _page.canvas,
      elements: shown,
      agentLayer: layer,
    );
  }
}
