/// The page document: the unit that is saved, loaded and indexed.
library;

import 'dart:convert';
import 'dart:math' as math;

import '../util/geometry.dart';
import '../util/json_read.dart';
import '../util/ulid.dart';
import 'agent_changes.dart';
import 'elements.dart';
import 'marked_text.dart';
import 'sheets.dart';

/// The ruling drawn behind a page's content.
enum PageBackgroundKind { blank, grid, ruled, dotted }

/// The paper a page is drawn on.
class PageBackground {
  const PageBackground({
    this.kind = PageBackgroundKind.blank,
    this.spacing = 24,
    this.lineColor = 0x1F000000,
    this.paperColor = 0xFFFFFFFF,
  });

  static const PageBackground defaults = PageBackground();

  final PageBackgroundKind kind;

  /// Grid or rule spacing in page-space pixels.
  final double spacing;

  /// Rule colour as 32-bit ARGB.
  final int lineColor;

  /// Paper colour as 32-bit ARGB.
  final int paperColor;

  PageBackground copyWith({
    PageBackgroundKind? kind,
    double? spacing,
    int? lineColor,
    int? paperColor,
  }) => PageBackground(
    kind: kind ?? this.kind,
    spacing: spacing ?? this.spacing,
    lineColor: lineColor ?? this.lineColor,
    paperColor: paperColor ?? this.paperColor,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'spacing': spacing,
    'lineColor': lineColor,
    'paperColor': paperColor,
  };

  static PageBackground fromJson(Map<String, Object?> json) => PageBackground(
    kind: readEnum(
      json,
      'kind',
      PageBackgroundKind.values,
      PageBackgroundKind.blank,
    ),
    spacing: readDouble(json, 'spacing', 24),
    lineColor: readInt(json, 'lineColor', 0x1F000000),
    paperColor: readInt(json, 'paperColor', 0xFFFFFFFF),
  );
}

/// The typefaces the text of a page that names none of its own is set in.
///
/// A page names the one it is set in ([CanvasSettings.typeface]), so that a
/// change of what new pages are set in leaves every line and all handwriting
/// of an older one where they were.
abstract final class PageTypefaces {
  /// That of a page that says none: every page made before they said it.
  static const String unsaid = 'Libertinus Sans';

  /// That of a page made now.
  static const String current = 'Source Sans 3';
}

/// Canvas-level settings for a page.
class CanvasSettings {
  const CanvasSettings({
    this.background = PageBackground.defaults,
    this.paperWidth,
    this.layout = NoteLayout.canvas,
    this.sheets,
    this.typeface = PageTypefaces.unsaid,
  });

  /// Those of a page that says nothing of itself.
  static const CanvasSettings defaults = CanvasSettings();

  /// Those a page made now begins with.
  static const CanvasSettings fresh = CanvasSettings(
    typeface: PageTypefaces.current,
  );

  final PageBackground background;

  /// Width of the printable column in page-space pixels, or null for a truly
  /// unbounded canvas.
  ///
  /// A page always runs on without end to the right; this only draws a guide
  /// and sets the wrap width for new text boxes, the way OneNote's page-width
  /// rule does.
  final double? paperWidth;

  /// Whether the page is shown as one paper or as sheets.
  final NoteLayout layout;

  /// The sheets the page is cut into while shown as [NoteLayout.pages]:
  /// kept while it is shown as one paper, so that shown as sheets again it
  /// has those it had. Null for a page never shown as sheets.
  final Sheets? sheets;

  /// What text that names no typeface of its own is set in.
  final String typeface;

  /// The sheets the page is shown on, if it is shown as sheets.
  Sheets? get sheetsShown => layout == NoteLayout.pages ? sheets : null;

  CanvasSettings copyWith({
    PageBackground? background,
    double? paperWidth,
    bool clearPaperWidth = false,
    NoteLayout? layout,
    Sheets? sheets,
    String? typeface,
  }) => CanvasSettings(
    background: background ?? this.background,
    paperWidth: clearPaperWidth ? null : (paperWidth ?? this.paperWidth),
    layout: layout ?? this.layout,
    sheets: sheets ?? this.sheets,
    typeface: typeface ?? this.typeface,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'background': background.toJson(),
    if (paperWidth != null) 'paperWidth': paperWidth,
    if (layout != NoteLayout.canvas) 'layout': layout.name,
    if (sheets case final sheets?) 'sheets': sheets.toJson(),
    if (typeface != PageTypefaces.unsaid) 'typeface': typeface,
  };

  static CanvasSettings fromJson(Map<String, Object?> json) {
    final layout = readEnum(
      json,
      'layout',
      NoteLayout.values,
      NoteLayout.canvas,
    );
    final sheets = switch (readObjectOrNull(json, 'sheets')) {
      final sheets? => Sheets.fromJson(sheets),
      null => null,
    };
    return CanvasSettings(
      background: PageBackground.fromJson(readObject(json, 'background')),
      paperWidth: readDoubleOrNull(json, 'paperWidth'),
      // Shown as sheets, a page always has some.
      layout: layout,
      sheets: layout == NoteLayout.pages ? sheets ?? Sheets() : sheets,
      typeface: switch (readStringOrNull(json, 'typeface')) {
        null || '' => PageTypefaces.unsaid,
        final said => said,
      },
    );
  }
}

/// The full contents of one page.
///
/// This is the object serialised to the `.json` page format and stored as the
/// page body in SQLite. It is immutable: edits produce a new document with a
/// higher [revision], which makes undo/redo a matter of keeping references and
/// lets the renderer compare identity to decide what to repaint.
class PageDocument {
  PageDocument({
    required this.id,
    this.revision = 0,
    this.canvas = CanvasSettings.defaults,
    this.elements = const <NoteElement>[],
    this.agentLayer,
  });

  /// Creates an empty page as one made now is, with a fresh identifier
  /// unless it has one.
  factory PageDocument.empty({String? id}) =>
      PageDocument(id: id ?? Ulid.generate(), canvas: CanvasSettings.fresh);

  /// The version of the on-disk format this build writes.
  ///
  /// Bump only for changes a previous build could not safely ignore; additive
  /// fields do not need a new version because every reader tolerates unknown
  /// keys.
  static const int currentFormatVersion = 1;

  /// The version of a page that agents have changed (ADR 59): its text
  /// holds what they hid, which a build that does not know it would show.
  static const int agentFormatVersion = 2;

  /// The version of the format this page is written in.
  int get formatVersion =>
      agentLayer == null ? currentFormatVersion : agentFormatVersion;

  /// Matches the owning page's identifier in the database.
  final String id;

  /// Monotonically increasing edit counter, used for conflict detection and
  /// for skipping redundant saves.
  final int revision;

  final CanvasSettings canvas;

  /// Elements in paint order; see [sortedByZ] for the guaranteed ordering.
  ///
  /// Only what is shown: what agents hid, and what changes switched off
  /// added, is in [agentLayer].
  final List<NoteElement> elements;

  /// What agents changed on the page, and what of it is not shown; null
  /// for a page no agent has changed.
  final AgentLayer? agentLayer;

  /// [agentLayer] with [elements] carried into it, once that has been
  /// worked out — as the page is written — for the edits made after it to
  /// build on, each written carrying in only what changed since.
  AgentLayer? _settledLayer;

  /// The layer an edit of this page builds on.
  AgentLayer? get _layerToEdit => _settledLayer ?? agentLayer;

  /// [agentLayer] settled with [elements], remembered when it leaves
  /// [elements] as they are.
  (List<NoteElement>, AgentLayer)? _settle() {
    final layer = agentLayer;
    if (layer == null) return null;
    final (shown, settled) = layer.settled(elements);
    if (identical(shown, elements)) _settledLayer = settled;
    return (shown, settled);
  }

  /// The changes agents made to this page, oldest first.
  List<AgentChange> get agentChanges =>
      agentLayer?.changes ?? const <AgentChange>[];

  /// For each text box shown that agents changed, by its id, where in each
  /// of its paragraphs they added text and hid it — worked out once for
  /// this page as it is.
  late final Map<String, List<ShownMarks>> agentTextMarks = () {
    final settled = _settle();
    if (settled == null) return const <String, List<ShownMarks>>{};
    final (shown, layer) = settled;
    final off = layer.off;
    return <String, List<ShownMarks>>{
      for (final element in shown)
        if (layer.texts[element.id] case final text?)
          element.id: MarkedText.shownMarks(text, off),
    };
  }();

  /// The elements other than text agents added, shown, and those they hid,
  /// not shown, each with the change that did it.
  late final List<({NoteElement element, String change, bool hidden})>
  agentElements = () {
    final layer = agentLayer;
    if (layer == null) {
      return const <({NoteElement element, String change, bool hidden})>[];
    }
    final off = layer.off;
    return <({NoteElement element, String change, bool hidden})>[
      for (final element in elements)
        if (layer.marks[element.id]?.addedBy case final change?)
          (element: element, change: change, hidden: false),
      for (final element in layer.hidden)
        if (_hiddenBy(element, layer, off) case final change?)
          (element: element, change: change, hidden: true),
    ];
  }();

  /// The change that is on and hides [element], if one does: of a text
  /// box, the first that hid any of it.
  static String? _hiddenBy(
    NoteElement element,
    AgentLayer layer,
    Set<String> off,
  ) {
    if (layer.marks[element.id] case final marks?) {
      for (final change in marks.hiddenBy) {
        if (!off.contains(change)) return change;
      }
      return null;
    }
    final text = layer.texts[element.id];
    if (text == null) return null;
    for (final block in text) {
      for (final run in block.runs) {
        for (final change in run.marks.hiddenBy) {
          if (!off.contains(change)) return change;
        }
      }
    }
    return null;
  }

  /// This page with [change] switched on — what it added shown, what it
  /// hid hidden — or off.
  PageDocument withAgentChangeSwitched(String change, {required bool on}) {
    final layer = _layerToEdit;
    if (layer == null || layer.change(change)?.on == on) return this;
    final (shown, switched) = layer.switched(elements, change, on: on);
    return _with(shown, switched);
  }

  /// This page with [change] let go of as it is now: kept, if it is on —
  /// what it hid gone for good, what it added no longer marked — or
  /// removed, if it is off. Its marks are gone either way.
  PageDocument withAgentChangeLetGo(String change) {
    final layer = _layerToEdit;
    if (layer == null || layer.change(change) == null) return this;
    final (shown, left) = layer.letGo(elements, change);
    return _with(shown, left);
  }

  /// This page with every change let go of, as [withAgentChangeLetGo]
  /// lets go of one.
  PageDocument withAgentChangesLetGo() {
    var page = this;
    for (final change in agentChanges) {
      page = page.withAgentChangeLetGo(change.id);
    }
    return page;
  }

  /// This page with what is shown of it now carried into what agents
  /// changed — as it is before it is written.
  PageDocument get settled {
    final layer = agentLayer;
    if (layer == null) return this;
    final (shown, settled) = _settle()!;
    return identical(settled, layer) ? this : _with(shown, settled);
  }

  /// This page as [elements] and [layer] make it, one edit on.
  PageDocument _with(List<NoteElement> elements, AgentLayer? layer) =>
      PageDocument(
        id: id,
        revision: revision + 1,
        canvas: canvas,
        elements: elements,
        agentLayer: layer,
      );

  /// The elements sorted back-to-front for painting.
  List<NoteElement> get sortedByZ {
    final sorted = List<NoteElement>.of(elements);
    sorted.sort((a, b) => a.z.compareTo(b.z));
    return sorted;
  }

  /// The bounding box of all content, or an empty box for a blank page.
  ///
  /// Drives "zoom to fit" and the scrollable extent of the infinite canvas.
  Aabb get contentBounds => NoteElement.boundsOf(elements);

  /// How far content spanning [bounds] has to move, right and down, to lie on
  /// the page: nothing when it already does.
  ///
  /// A page has a top-left corner, at (0, 0), and runs on without end to the
  /// right and downwards, as a OneNote page does. Nothing is placed above or
  /// left of the corner, and the view never scrolls there.
  static Vec2 shiftOntoPage(Aabb bounds) =>
      Vec2(math.max(0.0, -bounds.left), math.max(0.0, -bounds.top));

  /// This page with its content moved just far enough right and down to lie
  /// on the page, or this page when it already does — as a page kept from
  /// before pages had edges may not.
  PageDocument withContentOnPage() {
    if (elements.isEmpty) return this;
    final shift = shiftOntoPage(contentBounds);
    if (shift.x == 0 && shift.y == 0) return this;
    return copyWith(
      revision: revision + 1,
      elements: <NoteElement>[
        for (final element in elements)
          element.withFrame(element.frame.translate(shift.x, shift.y)),
      ],
    );
  }

  /// The highest paint order currently in use.
  int get topZ {
    var top = 0;
    for (final element in elements) {
      if (element.z > top) top = element.z;
    }
    return top;
  }

  /// Every asset referenced by this page: by what is shown, and by what
  /// agents hid or what changes switched off added, which may be shown
  /// again.
  Set<String> get referencedAssetIds => <String>{
    for (final element in elements) ...element.assetIds,
    ...?agentLayer?.assetIds,
  };

  /// This page referring to each asset in [ids] by the identifier it maps
  /// to — as a page brought in from elsewhere does once its pictures and
  /// files are stored here.
  PageDocument withAssetsRenamed(Map<String, String> ids) {
    if (agentLayer != null) {
      // What is hidden names its pictures too: the whole page is renamed,
      // as it is stored.
      return PageDocument.fromJson(
        jsonDecode(jsonEncode(_renamed(toJson(), ids))) as Map<String, Object?>,
      );
    }
    Object? rename(Object? value) => _renamed(value, ids);
    // Only what names one of [ids] is written out and read again:
    // handwriting, most of a page by weight, names no asset at all.
    bool names(NoteElement element) => element.assetIds.any(ids.containsKey);
    if (!elements.any(names)) return this;
    return copyWith(
      elements: <NoteElement>[
        for (final element in elements)
          if (!names(element))
            element
          else
            ?NoteElement.fromJson(
              jsonDecode(jsonEncode(rename(element.toJson())))
                  as Map<String, Object?>,
            ),
      ],
    );
  }

  /// [value], JSON, with each `assetId` in it named as [ids] maps it.
  static Object? _renamed(Object? value, Map<String, String> ids) =>
      switch (value) {
        Map<String, Object?>() => <String, Object?>{
          for (final entry in value.entries)
            entry.key: entry.key == 'assetId' && entry.value is String
                ? ids[entry.value] ?? entry.value
                : _renamed(entry.value, ids),
        },
        List<Object?>() => <Object?>[
          for (final item in value) _renamed(item, ids),
        ],
        _ => value,
      };

  /// Looks up an element by identifier, or null when it is not on this page.
  NoteElement? elementById(String elementId) {
    for (final element in elements) {
      if (element.id == elementId) return element;
    }
    return null;
  }

  /// The plain text of the page, used to build the full-text index and to
  /// generate list previews.
  String extractSearchText() {
    final buffer = StringBuffer();
    for (final element in sortedByZ) {
      element.writeSearchText(buffer);
    }
    return buffer.toString().trim();
  }

  PageDocument copyWith({
    int? revision,
    CanvasSettings? canvas,
    List<NoteElement>? elements,
  }) => PageDocument(
    id: id,
    revision: revision ?? this.revision,
    canvas: canvas ?? this.canvas,
    elements: elements ?? this.elements,
    agentLayer: _layerToEdit,
  );

  /// This page under the identifier [id], whole: what agents changed and
  /// hid on it too — as a page copied, or brought in, is.
  PageDocument withId(String id) => PageDocument(
    id: id,
    revision: revision,
    canvas: canvas,
    elements: elements,
    agentLayer: _layerToEdit,
  );

  /// Returns a copy with [element] added on top, bumping [revision].
  PageDocument withElementAdded(NoteElement element) => copyWith(
    revision: revision + 1,
    elements: <NoteElement>[...elements, element.withZ(topZ + 1)],
  );

  /// Returns a copy with the element sharing [replacement]'s id swapped out.
  ///
  /// Returns this document unchanged when no such element exists, so callers
  /// can apply edits optimistically.
  PageDocument withElementReplaced(NoteElement replacement) {
    final index = elements.indexWhere((e) => e.id == replacement.id);
    if (index < 0) return this;
    final updated = List<NoteElement>.of(elements);
    updated[index] = replacement;
    return copyWith(revision: revision + 1, elements: updated);
  }

  /// Returns a copy without the elements named in [elementIds].
  PageDocument withElementsRemoved(Set<String> elementIds) {
    if (elementIds.isEmpty) return this;
    final kept = <NoteElement>[
      for (final element in elements)
        if (!elementIds.contains(element.id)) element,
    ];
    if (kept.length == elements.length) return this;
    return copyWith(revision: revision + 1, elements: kept);
  }

  Map<String, Object?> toJson() {
    final (shown, layer) = switch (_settle()) {
      (final shown, final layer)? => (shown, layer),
      null => (elements, null),
    };
    return <String, Object?>{
      'formatVersion': formatVersion,
      'id': id,
      'revision': revision,
      'canvas': canvas.toJson(),
      if (layer != null)
        'agentChanges': <Object?>[
          for (final change in layer.changes) change.toJson(),
        ],
      'elements': <Object?>[
        for (final element in shown)
          layer == null ? element.toJson() : layer.jsonOf(element),
        if (layer != null)
          for (final element in layer.hidden) layer.jsonOf(element),
      ],
    };
  }

  /// Decodes a page document.
  ///
  /// Unknown element types are skipped rather than treated as corruption, so a
  /// page written by a newer build still opens here: whatever its
  /// `formatVersion`, what this build understands of it is read, as a hard
  /// failure would lock the user out of their own notes.
  factory PageDocument.fromJson(Map<String, Object?> json) {
    final elements = <NoteElement>[];
    // A page agents changed carries their marks, read only where it may.
    final marked = readInt(json, 'formatVersion', 1) >= agentFormatVersion;
    final texts = <String, List<MarkedBlock>>{};
    final marks = <String, ChangeMarks>{};
    for (final raw in readObjectList(json, 'elements')) {
      final element = NoteElement.fromJson(raw);
      if (element == null) continue;
      elements.add(element);
      if (!marked) continue;
      if (element is TextElement) {
        final blocks = <MarkedBlock>[
          for (final block in readObjectList(raw, 'blocks'))
            MarkedBlock.fromJson(block),
        ];
        if (blocks.any((block) => block.isMarked)) texts[element.id] = blocks;
      } else {
        final own = ChangeMarks.fromJson(raw);
        if (!own.isEmpty) marks[element.id] = own;
      }
    }
    final changes = <AgentChange>[
      if (marked)
        for (final change in readObjectList(json, 'agentChanges'))
          AgentChange.fromJson(change),
    ];
    final (shown, layer) = AgentLayer.split(
      elements,
      changes: changes,
      texts: texts,
      marks: marks,
    );
    return PageDocument(
      id: readString(json, 'id'),
      revision: readInt(json, 'revision'),
      canvas: CanvasSettings.fromJson(readObject(json, 'canvas')),
      elements: shown,
      agentLayer: layer,
    );
  }

  /// Encodes the document as compact JSON, as [toJson] has it.
  ///
  /// Each element's JSON is written once and kept with it. Elements are
  /// immutable, so a page saved again after an edit writes out only what the
  /// edit changed: a stroke added to a page of handwriting, not the page.
  String encode() {
    if (agentLayer != null) return jsonEncode(toJson());
    final head = jsonEncode(<String, Object?>{
      'formatVersion': currentFormatVersion,
      'id': id,
      'revision': revision,
      'canvas': canvas.toJson(),
    });
    final json = StringBuffer(head.substring(0, head.length - 1))
      ..write(',"elements":[');
    for (var i = 0; i < elements.length; i++) {
      final element = elements[i];
      if (i > 0) json.write(',');
      json.write(_elementJson[element] ??= element.encode());
    }
    json.write(']}');
    return json.toString();
  }

  static final Expando<String> _elementJson = Expando<String>('element JSON');

  /// Decodes a document from a JSON string.
  ///
  /// Throws [PageFormatException] when [source] is not a JSON object.
  factory PageDocument.decode(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw PageFormatException('Page is not valid JSON: ${error.message}');
    }
    if (decoded is! Map) {
      throw PageFormatException('Page must be a JSON object');
    }
    return PageDocument.fromJson(decoded.cast<String, Object?>());
  }
}
