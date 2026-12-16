/// A page there already changed by an agent (ADR 59): each call one change,
/// made of what it adds and what it hides, marked as the agent's in the
/// page, which the person can switch off and on, keep, or remove.
library;

import 'dart:io';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_interchange/aantekening_interchange.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'chat_trace.dart';
import 'mcp_server.dart';
import 'note_tools.dart';

/// The `edit_page` tool, on the notes in [_store], marking each change as
/// the agent's that [_agent] names.
final class PageEditing {
  PageEditing(
    this._store, {
    required this.agent,
    DateTime Function()? clock,
    this.trace,
  }) : _clock = clock ?? DateTime.now;

  final AantekeningStore _store;
  final DateTime Function() _clock;

  /// What the agent calling is called, as it names itself.
  final String Function() agent;

  /// The chat of the app's the agent is in, told of each page changed.
  final ChatTrace? trace;

  McpTool tool(
    Future<List<ToolPart>> Function(Future<Object> Function()) fresh,
  ) => McpTool(
    name: 'edit_page',
    title: 'Edit page',
    description:
        'Changes a page that is there already, as one change of yours '
        'that the person sees marked as yours, and can undo, redo, keep '
        'or remove: nothing you do deletes or overwrites anything. Give '
        'the edits in order; each finds text as the page shows it after '
        'the edits before it. Text to find is copied from read_notes: '
        'plain, a short passage found once on the page — paragraphs '
        r'apart by a new line, formulas as $...$; Markdown marks (#, -, '
        '**) are not part of it. Elements are named by the ids '
        'read_notes lists after a page. If any edit cannot be made, '
        'none is, and it says why. If the person is writing on the page '
        'at that moment, the app keeps your version as a copy of it. '
        'Beyond text you can do with what is on the page what the person '
        'can: add a text box, a plot, a TikZ drawing or a picture where '
        'you choose, move and resize any of them, and change a plot or a '
        'drawing. Places are in page units, as read_notes gives each '
        'element\'s: x to the right, y down, a page some 794 wide.',
    parameters: <String, Map<String, Object?>>{
      'page_id': <String, Object?>{
        'type': 'string',
        'description': 'The id of the page to change.',
      },
      'why': <String, Object?>{
        'type': 'string',
        'description':
            'What the change does, in a few words, as the person will '
            'see it beside it: "Gave the wavelength as a formula".',
      },
      'edits': <String, Object?>{
        'type': 'array',
        'description': 'The edits, in order.',
        'items': <String, Object?>{
          'type': 'object',
          'properties': <String, Object?>{
            'replace': <String, Object?>{
              'type': 'string',
              'description':
                  'Text to replace with "with": it is hidden, and the '
                  'new text added after it.',
            },
            'with': <String, Object?>{
              'type': 'string',
              'description':
                  'What replaces it: plain text, paragraphs apart by a '
                  r'new line, formulas as $...$; empty to hide it only.',
            },
            'add_after': <String, Object?>{
              'type': 'string',
              'description':
                  'Text in the paragraph after which "content" is '
                  'added, as paragraphs of their own.',
            },
            'add_to': <String, Object?>{
              'type': 'string',
              'description':
                  'The id of a text box at whose end "content" is '
                  'added.',
            },
            'content': <String, Object?>{
              'type': 'string',
              'description':
                  'What add_after, add_to and add_box add: LaTeX, as '
                  'create_page takes it.',
            },
            'add_box': <String, Object?>{
              'type': 'boolean',
              'description':
                  'Adds "content" in a text box of its own, beneath '
                  'what is on the page.',
            },
            'add_plot': <String, Object?>{
              'type': 'object',
              'description':
                  'Adds a plot, as create_page\'s plots are given, to '
                  'the right of what is on the page.',
            },
            'add_drawing': <String, Object?>{
              'type': 'string',
              'description':
                  'Adds a drawing of its own: a tikzpicture environment, '
                  'set beneath what is on the page or where "at" says.',
            },
            'add_picture': <String, Object?>{
              'type': 'string',
              'description':
                  'Adds a picture from a file on this computer, by its '
                  'absolute path: PNG, JPEG, GIF or WebP.',
            },
            'move': <String, Object?>{
              'type': 'string',
              'description':
                  'The id of an element to move, or resize, to "at".',
            },
            'change_plot': <String, Object?>{
              'type': 'string',
              'description':
                  'The id of a plot to draw anew from "plot", where it is.',
            },
            'plot': <String, Object?>{
              'type': 'object',
              'description': 'For change_plot: the plot, as add_plot takes it.',
            },
            'change_drawing': <String, Object?>{
              'type': 'string',
              'description':
                  'The id of a TikZ drawing to draw anew from "tikz", '
                  'where it is.',
            },
            'tikz': <String, Object?>{
              'type': 'string',
              'description': 'For change_drawing: the tikzpicture.',
            },
            'at': <String, Object?>{
              'type': 'object',
              'description':
                  'Where add_box, add_plot, add_drawing, add_picture and '
                  'move put it: x and y of its top left corner, and, if '
                  'not as it is, width and height. Handwriting and '
                  'printouts are moved, not resized.',
              'properties': <String, Object?>{
                'x': <String, Object?>{'type': 'number'},
                'y': <String, Object?>{'type': 'number'},
                'width': <String, Object?>{'type': 'number'},
                'height': <String, Object?>{'type': 'number'},
              },
            },
            'hide': <String, Object?>{
              'type': 'string',
              'description':
                  'The id of an element to hide: a text box, a plot, a '
                  'picture or a drawing.',
            },
            'element_id': <String, Object?>{
              'type': 'string',
              'description':
                  'For replace and add_after: the text box to look in, '
                  'if the text is in more than one.',
            },
          },
        },
      },
    },
    required: const <String>['page_id', 'why', 'edits'],
    readOnly: false,
    call: (arguments) => fresh(
      () => _edit(
        pageId: _string(arguments, 'page_id'),
        why: _string(arguments, 'why'),
        edits: switch (arguments['edits']) {
          final List<Object?> edits when edits.isNotEmpty => edits,
          _ => throw const ToolFailure(
            'edits is missing: it is a list of edits.',
          ),
        },
      ),
    ),
  );

  Future<String> _edit({
    required String pageId,
    required String why,
    required List<Object?> edits,
  }) async {
    final page = await _store.pages.findPage(pageId);
    if (page == null || page.isDeleted) {
      throw ToolFailure('There is no page $pageId.');
    }
    final document =
        await _store.pages.loadDocument(pageId) ??
        PageDocument.empty(id: pageId);
    final at = _clock().millisecondsSinceEpoch;
    final change = AgentChange(
      id: Ulid.generate(),
      by: agent(),
      at: at,
      why: why.trim(),
    );
    final edit = AgentEdit(document, change);
    final done = <String>[];
    for (final (index, raw) in edits.indexed) {
      final number = index + 1;
      if (raw is! Map<String, Object?>) {
        throw ToolFailure('Edit $number is not an object.');
      }
      try {
        done.add(await _apply(edit, raw, document, at: at));
      } on AgentEditFailure catch (failure) {
        throw ToolFailure(
          'Edit $number could not be made, so none was: ${failure.message}',
        );
      } on ToolFailure catch (failure) {
        throw ToolFailure(
          'Edit $number could not be made, so none was: ${failure.message}',
        );
      }
    }
    await _store.pages.saveDocument(pageId, edit.finish());
    trace?.record('edited', pageId);
    // Written to the notes folder now, for the app to read.
    await _store.pages.idle;
    await _store.mirror?.flush();
    return 'Changed the page ${page.title.trim().isEmpty ? 'Untitled' : page.title.trim()} '
        '(${done.join('; ')}), marked as yours: "${change.why}". The person '
        'sees it within a moment, and can undo it.';
  }

  /// Makes the edit [raw] asks of [edit]; what it did, in a few words.
  Future<String> _apply(
    AgentEdit edit,
    Map<String, Object?> raw,
    PageDocument page, {
    required int at,
  }) async {
    final elementId = _stringOrNull(raw, 'element_id');
    final place = _at(raw);
    if (raw['replace'] case final String find when find.isNotEmpty) {
      final replacement = raw['with'];
      if (replacement is! String) {
        throw const ToolFailure('replace needs "with": the text to put in.');
      }
      _tryForms(find, (form) {
        edit.replace(form, replacement, elementId: elementId);
      });
      return replacement.isEmpty ? 'hid a passage' : 'replaced a passage';
    }
    if (raw['add_after'] case final String after when after.isNotEmpty) {
      final blocks = _blocks(raw, at: at);
      _tryForms(after, (form) {
        edit.addParagraphs(blocks, after: form, elementId: elementId);
      });
      return 'added ${_paragraphs(blocks.length)}';
    }
    if (raw['add_to'] case final String box when box.isNotEmpty) {
      final blocks = _blocks(raw, at: at);
      edit.addParagraphs(blocks, elementId: box);
      return 'added ${_paragraphs(blocks.length)}';
    }
    if (raw['add_box'] == true) {
      final blocks = _blocks(raw, at: at);
      final below = page.contentBounds;
      const frame = LatexImporter.boxFrame;
      edit.addElement(
        TextElement(
          id: Ulid.generate(),
          frame: _placed(
            place,
            Frame(
              x: frame.x,
              y: page.elements.isEmpty ? frame.y : below.bottom + 40,
              width: frame.width,
              height: frame.height,
            ),
          ),
          createdAt: at,
          updatedAt: at,
          blocks: blocks,
        ),
      );
      return 'added a text box';
    }
    if (raw['add_plot'] case final Object plot?) {
      final data = NoteTools.plotOf(plot, 1);
      final bounds = page.contentBounds;
      final window = data.window;
      const width = NoteTools.plotWidth;
      final height = data.inSpace
          ? width * 0.85
          : (width * window.height / window.width).clamp(200.0, 720.0);
      edit.addElement(
        PlotElement(
          id: Ulid.generate(),
          frame: _placed(
            place,
            Frame(
              x: page.elements.isEmpty ? 40 : bounds.right + 40,
              y: page.elements.isEmpty ? 120 : bounds.top,
              width: width,
              height: height,
            ),
          ),
          createdAt: at,
          updatedAt: at,
          plot: data,
        ),
      );
      return 'added a plot';
    }
    if (raw['add_drawing'] case final String source
        when source.trim().isNotEmpty) {
      edit.addElement(
        TikzElement(
          id: Ulid.generate(),
          frame: _placed(place, _beneath(page, drawingWidth, drawingHeight)),
          createdAt: at,
          updatedAt: at,
          source: _tikz(source),
        ),
      );
      return 'added a drawing';
    }
    if (raw['add_picture'] case final String path when path.isNotEmpty) {
      final picture = await _picture(path, at: at);
      edit.addElement(
        picture.withFrame(
          _placed(
            place,
            _beneath(page, picture.frame.width, picture.frame.height),
            keepShape: true,
          ),
        ),
      );
      return 'added a picture';
    }
    if (raw['move'] case final String id when id.isNotEmpty) {
      if (place == null) {
        throw const ToolFailure('move needs "at": where to put it.');
      }
      final element = _shown(page, id);
      final fixed = element is InkElement || element is PdfElement;
      final frame = fixed
          ? element.frame.copyWith(x: place.x, y: place.y)
          : _placed(place, element.frame);
      _redo(edit, element, at: at, (copy) => copy.withFrame(frame));
      return fixed || (place.width == null && place.height == null)
          ? 'moved an element'
          : 'moved and resized an element';
    }
    if (raw['change_plot'] case final String id when id.isNotEmpty) {
      final element = _shown(page, id);
      if (element is! PlotElement) {
        throw ToolFailure('$id is not a plot.');
      }
      final plot = raw['plot'];
      if (plot == null) {
        throw const ToolFailure('change_plot needs "plot": the plot.');
      }
      final data = NoteTools.plotOf(plot, 1);
      _redo(
        edit,
        element,
        at: at,
        (copy) => (copy as PlotElement).copyWith(plot: data),
      );
      return 'changed a plot';
    }
    if (raw['change_drawing'] case final String id when id.isNotEmpty) {
      final element = _shown(page, id);
      if (element is! TikzElement) {
        throw ToolFailure(
          '$id is not a TikZ drawing: handwriting cannot be changed, only '
          'hidden, and a drawing added.',
        );
      }
      final source = raw['tikz'];
      if (source is! String || source.trim().isEmpty) {
        throw const ToolFailure('change_drawing needs "tikz": the picture.');
      }
      _redo(
        edit,
        element,
        at: at,
        (copy) => (copy as TikzElement).copyWith(source: _tikz(source)),
      );
      return 'changed a drawing';
    }
    if (raw['hide'] case final String id when id.isNotEmpty) {
      edit.hideElement(id);
      return 'hid an element';
    }
    throw const ToolFailure(
      'It asks for nothing: give replace, add_after, add_to, add_box, '
      'add_plot, add_drawing, add_picture, move, change_plot, '
      'change_drawing or hide.',
    );
  }

  /// How large a drawing is made, if "at" does not say.
  static const double drawingWidth = 400;
  static const double drawingHeight = 300;

  /// How wide a picture is made at most, if "at" does not say.
  static const double pictureWidth = 640;

  /// Where [raw]'s "at" puts what it adds; null if it does not say.
  static ({double x, double y, double? width, double? height})? _at(
    Map<String, Object?> raw,
  ) {
    final at = raw['at'];
    if (at == null) return null;
    if (at is! Map<String, Object?>) {
      throw const ToolFailure('at is an object: x, y, width, height.');
    }
    double? number(String name) => switch (at[name]) {
      final num value => value.toDouble(),
      null => null,
      _ => throw ToolFailure('at.$name is a number.'),
    };
    final x = number('x');
    final y = number('y');
    if (x == null || y == null) {
      throw const ToolFailure('at needs x and y.');
    }
    final width = number('width');
    final height = number('height');
    if ((width != null && width < 8) || (height != null && height < 8)) {
      throw const ToolFailure('at.width and at.height are 8 or more.');
    }
    return (x: x, y: y, width: width, height: height);
  }

  /// [frame] put where [place] says, if it says; with [keepShape], a width
  /// or height given alone keeps the other in proportion.
  static Frame _placed(
    ({double x, double y, double? width, double? height})? place,
    Frame frame, {
    bool keepShape = false,
  }) {
    if (place == null) return frame;
    var width = place.width ?? frame.width;
    var height = place.height ?? frame.height;
    if (keepShape && (place.width == null) != (place.height == null)) {
      final shape = frame.height / frame.width;
      if (place.width != null) {
        height = width * shape;
      } else {
        width = height / shape;
      }
    }
    return Frame(x: place.x, y: place.y, width: width, height: height);
  }

  /// A frame [width] by [height] beneath what is on [page].
  static Frame _beneath(PageDocument page, double width, double height) =>
      Frame(
        x: LatexImporter.boxFrame.x,
        y: page.elements.isEmpty
            ? LatexImporter.boxFrame.y
            : page.contentBounds.bottom + 40,
        width: width,
        height: height,
      );

  /// The element [id], shown on [page].
  static NoteElement _shown(PageDocument page, String id) {
    for (final element in page.elements) {
      if (element.id == id) return element;
    }
    throw ToolFailure('There is no element $id shown on the page.');
  }

  /// Hides [element] and adds a copy of it, made as [changed] says: so it
  /// changes as one change of the agent's, undone by showing it again.
  static void _redo(
    AgentEdit edit,
    NoteElement element,
    NoteElement Function(NoteElement copy) changed, {
    required int at,
  }) {
    final copy = NoteElement.copiesOf(<NoteElement>[element], now: at).single;
    edit
      ..hideElement(element.id)
      ..addElement(changed(copy).withZ(element.z));
  }

  /// [source] as a drawing: a tikzpicture, put in one if it is only its
  /// body.
  static String _tikz(String source) {
    final trimmed = source.trim();
    if (trimmed.contains(r'\begin{tikzpicture}') ||
        trimmed.startsWith(r'\tikz')) {
      return trimmed;
    }
    return '\\begin{tikzpicture}\n$trimmed\n\\end{tikzpicture}';
  }

  /// The picture in the file at [path], put in the notes, as wide as it is
  /// or [pictureWidth], whichever is less.
  Future<ImageElement> _picture(String path, {required int at}) async {
    if (!p.isAbsolute(path)) {
      throw ToolFailure('$path is not an absolute path.');
    }
    final file = File(path);
    if (!file.existsSync()) throw ToolFailure('There is no file $path.');
    final mime = AssetStore.mimeTypeForPath(path);
    if (!const <String>{
      'image/png',
      'image/jpeg',
      'image/gif',
      'image/webp',
    }.contains(mime)) {
      throw ToolFailure('$path is not a PNG, JPEG, GIF or WebP picture.');
    }
    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw ToolFailure('$path could not be read.');
    final asset = await _store.assets.importBytes(
      bytes,
      mimeType: mime,
      originalName: p.basename(path),
    );
    final width = decoded.width.toDouble().clamp(8.0, pictureWidth);
    return ImageElement(
      id: Ulid.generate(),
      frame: Frame(
        x: 0,
        y: 0,
        width: width,
        height: width * decoded.height / decoded.width,
      ),
      createdAt: at,
      updatedAt: at,
      assetId: asset.id,
      altText: p.basenameWithoutExtension(path),
    );
  }

  /// Does [step] with [text] as it is given, and, if that is not found,
  /// as it reads without the marks of Markdown that read_notes writes.
  static void _tryForms(String text, void Function(String form) step) {
    try {
      step(text);
    } on AgentEditFailure {
      final plain = plainOf(text);
      if (plain == text || plain.isEmpty) rethrow;
      step(plain);
    }
  }

  /// [markdown] as it reads on the page: without the marks of headings,
  /// lists, quotations, emphasis and highlights, and a formula on its own
  /// as one in the text.
  static String plainOf(String markdown) => markdown
      .split('\n')
      .map(
        (line) => line
            .replaceFirst(
              RegExp(r'^\s*(#{1,6} |[-*] (\[[ x]\] )?|\d+\. |> )'),
              '',
            )
            .replaceAllMapped(RegExp(r'\$\$(.+?)\$\$'), (m) => '\$${m[1]}\$')
            .replaceAllMapped(RegExp(r'(\*\*|__|==)(.+?)\1'), (m) => m[2]!)
            .replaceAllMapped(
              RegExp(r'(?<![\w*])\*(?!\s)([^*]+?)\*'),
              (m) => m[1]!,
            )
            .replaceAllMapped(RegExp('`([^`]+)`'), (m) => m[1]!),
      )
      .join('\n');

  /// The paragraphs the LaTeX in [raw]'s `content` makes.
  static List<TextBlock> _blocks(Map<String, Object?> raw, {required int at}) {
    final content = raw['content'];
    if (content is! String || content.trim().isEmpty) {
      throw const ToolFailure('It needs "content": the LaTeX to add.');
    }
    final latex = LatexText.read(content);
    final document = LatexImporter.documentOf(latex, id: 'added', at: at);
    final blocks = <TextBlock>[
      for (final element in document.elements)
        if (element is TextElement) ...element.blocks,
    ];
    if (blocks.isEmpty) {
      throw const ToolFailure('The content holds no text to add.');
    }
    return blocks;
  }

  static String _paragraphs(int n) => n == 1 ? 'a paragraph' : '$n paragraphs';

  static String _string(Map<String, Object?> arguments, String name) {
    final value = arguments[name];
    if (value is String && value.trim().isNotEmpty) return value;
    throw ToolFailure('$name is missing: it is a string.');
  }

  static String? _stringOrNull(Map<String, Object?> arguments, String name) {
    final value = arguments[name];
    return value is String && value.isNotEmpty ? value : null;
  }
}
