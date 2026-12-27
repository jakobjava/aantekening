/// The boards of the page: what is drawn with, the ink picked, the text and how
/// the page is seen, each set in rows of samples and with sliders (ADR 73).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../commands/app_command.dart';
import '../commands/fuzzy.dart';
import '../commands/shortcuts.dart';
import '../layer/board.dart';
import '../layer/layer.dart';
import '../look/chooser.dart';
import '../look/colour_picker.dart';
import '../look/line_icon.dart';
import '../look/marks.dart';
import '../look/palette.dart';
import '../modes/mode_keys.dart';
import 'agent_changes_view.dart';
import 'ink_sample.dart';
import 'page_commands.dart';
import 'page_minimap.dart';
import 'palette.dart';
import 'shape_glyph.dart';
import 'text/text_box_controller.dart';
import 'text/text_styles.dart';
import 'text/typefaces.dart';

/// Opens the page's boards, setting things through [commands] and asking what
/// needs a window of its own — another colour, a typeface by name — over
/// [context].
class PageBoards {
  const PageBoards(this.commands, this.context, this.ref);

  final PageCommands commands;
  final BuildContext context;
  final WidgetRef ref;

  TextBoxEditorController get _text => commands.text;
  CanvasController get _canvas => commands.canvas;

  /// The rows a board is opened at from draw mode.
  static const String colour = 'colour';
  static const String shape = 'shape';
  static const String fill = 'fill';

  /// The letter that goes to what shapes are filled with.
  static const String fillKey = 'f';

  void _open(
    String pressed,
    Board Function() board,
    Listenable changes, {
    String? at,
  }) {
    final layer = ref.read(layerProvider.notifier);
    layer.open(
      BoardPlace(layer.openedBy(pressed), board, changes, layer, at: at),
    );
  }

  /// What is drawn with, on the row [at] if given: with none of it in hand all
  /// there is, and while drawing what is in hand alone (ADR 78).
  void openDraw({String? at}) {
    if (_canvas.tool == CanvasTool.select) {
      return _open('d', _draw, _canvas, at: at);
    }
    // What the shapes are drawn as comes once it is asked for.
    var shapes = at == shape || at == fill;
    _open(
      'd',
      () => _inHand(shapes: shapes, showShapes: (shown) => shapes = shown),
      _canvas,
      at: at,
    );
  }

  /// The ink picked, to be drawn another way.
  void openInkPicked() => _open('s', _inkPicked, _canvas);

  /// The ink picked, if any is, or else what is drawn with: what the drawing
  /// menu is about just now. With the lasso in hand it stays, for the next
  /// thing to be picked.
  void openInk() => _canvas.selectionHasInk && _canvas.tool == CanvasTool.select
      ? openInkPicked()
      : openDraw();

  /// How the text being typed is set, or that of the boxes picked.
  void openText() =>
      _open('f', _format, Listenable.merge(<Listenable>[_text, _canvas]));

  /// How the page is seen.
  void openView() =>
      _open('z', _view, Listenable.merge(<Listenable>[_canvas, _canvas.view]));

  static const String _toRow = 'j k  from row to row';
  static const String _along = ', .  less and more';
  static const String _digits = '1 to 9  one of the samples';

  // --------------------------------------------------------------- colours

  /// Colours to choose from: none where [noneLabel] names it, the palette, those
  /// picked lately, the inverse where [offersInverse], and any other. Each is
  /// drawn as [seen] says it comes out.
  SampleRow _colours(
    String name, {
    required String id,
    required String key,
    required int? current,
    required ValueChanged<int?> onPicked,
    int Function(int color)? seen,
    String? noneLabel,
    bool offersInverse = false,
    bool enabled = true,
    bool named = true,
  }) {
    const none = 'x';
    const inverse = 'v';
    const more = '+';
    final recent = NotePalette.recent.value;
    final keys = galleryKeys(
      NotePalette.presets.length + recent.length,
      taken: const <String>{none, inverse, more},
    );
    final chosen = current == null || current == NoteColors.inverse
        ? current
        : NotePalette.opaque(current);
    Sample colour(String key, int color, String label, {bool parted = false}) =>
        Sample(
          label,
          key: key,
          run: () => onPicked(color),
          checked: color == chosen,
          parted: parted,
          look: Swatch(
            color == NoteColors.inverse || seen == null ? color : seen(color),
          ),
        );
    return SampleRow(
      name,
      id: id,
      key: key,
      small: true,
      enabled: enabled,
      named: named,
      samples: <Sample>[
        if (noneLabel != null)
          Sample(
            noneLabel,
            key: none,
            run: () => onPicked(null),
            checked: current == null,
            look: const Swatch(null),
          ),
        for (final (index, preset) in NotePalette.presets.indexed)
          colour(keys[index], preset.color, preset.name),
        if (offersInverse)
          colour(inverse, NotePalette.inverse.color, NotePalette.inverse.name),
        for (final (index, color) in recent.indexed)
          colour(
            keys[NotePalette.presets.length + index],
            color,
            NotePalette.nameOf(color),
            parted: index == 0,
          ),
        Sample(
          'More colours …',
          key: more,
          run: () => unawaited(_pickColour(current, onPicked)),
          stepped: false,
          look: const SizedBox.square(
            dimension: 20,
            child: Center(child: Mark(MarkShape.add, color: Palette.quiet)),
          ),
        ),
      ],
    );
  }

  Future<void> _pickColour(int? current, ValueChanged<int?> onPicked) async {
    final picked = await showColorPicker(
      context,
      initial: current ?? NotePalette.presets.first.color,
    );
    if (picked == null) return;
    NotePalette.remember(picked);
    onPicked(picked);
  }

  /// [color] as the highlighter lays it on paper.
  static int _marked(int color) => InkPainter.onWhite(
    (color & 0x00FFFFFF) | (PenSettings.highlighterAlpha << 24),
  ).toARGB32();

  // ------------------------------------------------------------------- ink

  static const List<double> _strengths = <double>[
    0.1,
    0.2,
    0.3,
    0.4,
    0.5,
    0.6,
    0.7,
    0.8,
    0.9,
    1,
  ];

  static String _points(double points) {
    final said = points.toStringAsFixed(1);
    return '${said.endsWith('.0') ? said.substring(0, said.length - 2) : said}'
        ' pt';
  }

  static String _percent(double part) => '${(part * 100).round()} %';

  /// [width] as it is set with the pointer: not finer than one can see.
  static double _rounded(double width) =>
      width < 10 ? (width * 10).round() / 10 : width.roundToDouble();

  /// What is set in one go with a slider is one step of undo.
  void _held(bool held) => held ? _canvas.holdUndo() : _canvas.letGoUndo();

  /// The ways a line is drawn, [current] of them now.
  static SampleRow _lines({
    required InkLine? current,
    required VoidCallback onKey,
    required ValueChanged<InkLine> onPicked,
    bool enabled = true,
    bool named = true,
  }) => SampleRow(
    'Line',
    id: 'line',
    key: '-',
    onKey: onKey,
    goes: false,
    enabled: enabled,
    named: named,
    samples: <Sample>[
      for (final line in InkLine.values)
        Sample(
          line.label,
          key: '${line.index + 1}',
          run: () => onPicked(line),
          checked: line == current,
          look: LineSample(line),
        ),
    ],
  );

  /// What can be taken in hand; [onTaken] once one is.
  SampleRow _tools({VoidCallback? onTaken}) {
    Sample take(String key, CanvasTool each, LineIcon icon) => Sample(
      toolName(each),
      key: key,
      run: () {
        onTaken?.call();
        commands.onToolSelected(each);
      },
      checked: _canvas.tool == each,
      after: After.leaves,
      look: LineIconView(icon, size: 18),
    );
    return SampleRow(
      '',
      id: 'tool',
      reach: true,
      even: true,
      samples: <Sample>[
        take('p', CanvasTool.pen, LineIcon.draw),
        take('h', CanvasTool.highlighter, LineIcon.highlighter),
        take('e', CanvasTool.eraser, LineIcon.eraser),
        take('s', CanvasTool.shape, LineIcon.shapes),
        take('l', CanvasTool.lasso, LineIcon.lasso),
      ],
    );
  }

  /// What [tool] is called.
  static String toolName(CanvasTool tool) => switch (tool) {
    CanvasTool.highlighter => 'Highlighter',
    CanvasTool.eraser => 'Eraser',
    CanvasTool.shape => 'Shapes',
    CanvasTool.lasso => 'Lasso select',
    CanvasTool.pen || CanvasTool.select => 'Pen',
  };

  /// The colour, the width and the line of what is drawn with; [named] as they
  /// stand under each other, where nothing else says which is which.
  (SampleRow, SlideRow, SampleRow) _ink({bool named = true}) {
    final ink = commands.ink;
    final marks = ink.tool == InkTool.highlighter;
    return (
      _colours(
        'Colour',
        id: colour,
        key: 'c',
        named: named,
        current: ink.color,
        offersInverse: !marks,
        seen: marks ? _marked : null,
        onPicked: (color) => commands.changeInk(
          commands.ink.copyWith(color: NotePalette.opaque(color!)),
        ),
      ),
      SlideRow(
        'Width',
        id: 'width',
        named: named,
        value: ink.width,
        stops: commands.inkWidths,
        said: _points,
        wedge: true,
        onSet: (width) =>
            commands.changeInk(commands.ink.copyWith(width: _rounded(width))),
        onStep: commands.stepInkWidth,
      ),
      _lines(
        named: named,
        current: _canvas.penSettings.line,
        onKey: commands.stepInkLine,
        onPicked: commands.drawLineAs,
        // A highlighter's is always whole.
        enabled: !marks,
      ),
    );
  }

  /// What shapes are filled with, and how strongly.
  (SampleRow, SlideRow) _shapeFill() {
    final filled = _canvas.penSettings.fill;
    return (
      _colours(
        'Fill',
        id: fill,
        key: fillKey,
        current: filled,
        noneLabel: 'No fill',
        onPicked: commands.fillShapesWith,
      ),
      _strength(
        filled,
        onKey: commands.stepFillStrength,
        onSet: commands.fillAsStrongAs,
      ),
    );
  }

  /// How strong the fill [filled] is.
  SlideRow _strength(
    int? filled, {
    required VoidCallback onKey,
    required ValueChanged<double> onSet,
    ValueChanged<bool>? onHeld,
  }) => SlideRow(
    'Strength',
    id: 'strength',
    key: 'o',
    written: 'o',
    onKey: onKey,
    goes: false,
    enabled: filled != null,
    value: filled == null ? 0.5 : PageCommands.strengthOf(filled),
    stops: _strengths,
    said: filled == null ? (_) => '' : _percent,
    onSet: onSet,
    onStep: (by) => onSet(
      PageCommands.stepped(_strengths, PageCommands.strengthOf(filled!), by),
    ),
    onHeld: onHeld,
  );

  /// Everything there is to draw with, none of it being in hand yet: the tools,
  /// their ink and what shapes are drawn as.
  Board _draw() {
    final tool = _canvas.tool;
    final ink = commands.ink;
    final shapes = tool == CanvasTool.shape;
    final inkTool = ink.tool == InkTool.highlighter
        ? CanvasTool.highlighter
        : CanvasTool.pen;
    final shown = tool == CanvasTool.select ? inkTool : tool;
    final (colours, width, line) = _ink();
    final (fills, strength) = _shapeFill();
    return Board(
      'Draw',
      <BoardPane>[
        BoardPane(
          'In hand',
          <BoardRow>[_tools()],
          aside: shapes ? _canvas.shapeKind.label : toolName(shown),
          sight: InkSample(
            tool: shown,
            ink: shapes ? _canvas.penSettings : ink,
            shape: _canvas.shapeKind,
          ),
          share: 0.52,
          least: 230,
        ),
        BoardPane('Ink', <BoardRow>[
          colours,
          width,
          line,
        ], aside: NotePalette.nameOf(ink.color)),
        BoardPane('Shape', <BoardRow>[
          _shapes(inHand: shapes),
          fills,
          strength,
        ], aside: shapes ? _canvas.shapeKind.label : 'with Shapes'),
      ],
      start: 'width',
      digits: colour,
      leavesPage: tool != CanvasTool.select,
      onDone: () {
        if (_canvas.tool == CanvasTool.select) commands.onToolSelected(inkTool);
      },
      tips: const <String>[
        'p h e s l  take it up',
        _toRow,
        _along,
        _digits,
        'Enter  draw with this',
      ],
    );
  }

  /// [row] alone in a pane of a strip, at least [least] wide and as much of it
  /// as that is.
  static BoardPane _alone(BoardRow row, double least) =>
      BoardPane('', <BoardRow>[row], share: least, least: least);

  /// How wide each is that stands alone, with all that is in it on one line: the
  /// colours with none picked lately, and the lines with their keys.
  static final double _coloursWide =
      24 + 27.0 * (NotePalette.presets.length + 2);
  static final double _coloursNamed = _coloursWide + 47;
  static const double _toolsWide = 200;
  static const double _widthWide = 200;
  static const double _linesWide = 270;
  static const double _shapesWide = 712;
  static const double _strengthWide = 227;

  /// What is in hand alone: a strip that stays while one draws. With the lasso
  /// it is about what that has picked. [shapes] is whether what they are drawn
  /// as is there though they are not in hand, as [showShapes] sets it.
  Board _inHand({
    required bool shapes,
    required ValueChanged<bool> showShapes,
  }) {
    final tool = _canvas.tool;
    final picked = tool.selects && _canvas.selectionHasInk;
    final shown = !picked && (shapes || tool == CanvasTool.shape);
    final (colours, width, line) = _ink(named: false);
    final (fills, strength) = _shapeFill();
    return Board(
      picked ? 'Ink picked' : toolName(tool),
      <BoardPane>[
        _alone(_tools(onTaken: () => showShapes(false)), _toolsWide),
        if (picked)
          ..._pickedPanes()
        else ...<BoardPane>[
          _alone(colours, _coloursWide),
          _alone(width, _widthWide),
          if (line.enabled) _alone(line, _linesWide),
          if (shown) ...<BoardPane>[
            _alone(
              _shapes(inHand: tool == CanvasTool.shape, named: false),
              _shapesWide,
            ),
            _alone(fills, _coloursNamed),
            _alone(strength, _strengthWide),
          ],
        ],
      ],
      start: 'width',
      digits: colour,
      strip: true,
      leavesPage: true,
      heard: commands.hasKeys,
      keys: <String, BoardKey>{
        if (!picked && !shown) ...<String, BoardKey>{
          's': (
            run: () {
              showShapes(true);
              commands.onToolSelected(CanvasTool.shape);
            },
            after: After.stays,
          ),
          fillKey: (run: () => showShapes(true), after: After.stays),
          'o': (run: commands.stepFillStrength, after: After.stays),
        },
        'u': (run: _canvas.undo, after: After.stays),
        'U': (run: _canvas.redo, after: After.stays),
        'd': (run: () {}, after: After.leaves),
      },
      tips: <String>[
        if (!picked && !shown) 'f  what shapes are filled with',
        _toRow,
        _along,
        _digits,
        'u U  undo and redo',
        'd  away with it',
      ],
    );
  }

  /// Every shape there is to drag out, by its kind.
  SampleRow _shapes({required bool inHand, bool named = true}) {
    final kinds = <ShapeKind>[
      for (final family in ShapeFamily.values) ...ShapeKind.of(family),
    ];
    final keys = galleryKeys(kinds.length);
    return SampleRow(
      'Shape',
      id: shape,
      key: 's',
      onKey: () {
        if (!inHand) commands.onToolSelected(CanvasTool.shape);
      },
      small: true,
      named: named,
      samples: <Sample>[
        for (final (index, kind) in kinds.indexed)
          Sample(
            kind.label,
            key: keys[index],
            run: () {
              _canvas.setShapeKind(kind);
              commands.onToolSelected(CanvasTool.shape);
            },
            checked: _canvas.shapeKind == kind,
            parted: index > 0 && kinds[index - 1].family != kind.family,
            look: ShapeGlyph(kind, size: 20),
          ),
      ],
    );
  }

  /// The same of the ink picked.
  Board _inkPicked() => Board(
    'Ink picked',
    _pickedPanes(),
    start: 'width',
    digits: colour,
    tips: const <String>[_toRow, _along, _digits],
  );

  /// How the ink picked is drawn, and what is filled of it: what there is to set
  /// of it, and no more.
  List<BoardPane> _pickedPanes() {
    final stroke = commands.pickedStroke;
    final filled = commands.pickedFilled?.fill;
    final penned = stroke != null && stroke.tool != InkTool.highlighter;
    final widths = penned
        ? PageCommands.penWidths
        : PageCommands.highlighterWidths;
    return <BoardPane>[
      _alone(
        _colours(
          'Colour',
          id: colour,
          key: 'c',
          named: false,
          current: stroke?.color,
          offersInverse: penned,
          seen: penned ? null : _marked,
          onPicked: (color) =>
              commands.colourPicked(NotePalette.opaque(color!)),
        ),
        _coloursWide,
      ),
      _alone(
        SlideRow(
          'Width',
          id: 'width',
          named: false,
          value: stroke?.width ?? widths.first,
          stops: widths,
          said: _points,
          wedge: true,
          onSet: (width) => commands.setPickedWidth(_rounded(width)),
          onStep: commands.stepPickedWidth,
          onHeld: _held,
        ),
        _widthWide,
      ),
      if (penned)
        _alone(
          _lines(
            named: false,
            current: stroke.line,
            onKey: commands.stepPickedLine,
            onPicked: commands.drawPickedAs,
          ),
          _linesWide,
        ),
      if (commands.pickedCanFill) ...<BoardPane>[
        _alone(
          _colours(
            'Fill',
            id: fill,
            key: fillKey,
            current: filled,
            noneLabel: 'No fill',
            onPicked: commands.fillPicked,
          ),
          _coloursNamed,
        ),
        _alone(
          _strength(
            filled,
            onKey: commands.stepPickedFillStrength,
            onSet: commands.fillPickedAsStrongAs,
            onHeld: _held,
          ),
          _strengthWide,
        ),
      ],
    ];
  }

  /// The keys of the pens in draw mode, which are those of the board: what has
  /// more to choose from opens it there.
  List<KeyGroup> drawKeys() {
    final tool = _canvas.tool;
    final ink = commands.ink;
    final pen = _canvas.penSettings;
    final filled = pen.fill;
    KeyAction take(String key, CanvasTool each, String label, LineIcon icon) =>
        KeyAction(
          key,
          label,
          run: () => commands.onToolSelected(each),
          checked: tool == each,
          icon: icon,
        );
    return <KeyGroup>[
      KeyGroup(title: 'Tools', <KeyAction>[
        take('p', CanvasTool.pen, 'Pen', LineIcon.draw),
        take('h', CanvasTool.highlighter, 'Highlighter', LineIcon.highlighter),
        take('e', CanvasTool.eraser, 'Eraser', LineIcon.eraser),
        KeyAction(
          's',
          'Shapes',
          run: () => openDraw(at: shape),
          checked: tool == CanvasTool.shape,
          icon: LineIcon.shapes,
        ),
        take('l', CanvasTool.lasso, 'Lasso select', LineIcon.lasso),
        KeyAction('d', '${toolName(tool)}: its menu', run: openDraw),
      ]),
      KeyGroup(title: 'Ink', <KeyAction>[
        for (final (index, preset) in NotePalette.presets.take(9).indexed)
          KeyAction(
            '${index + 1}',
            preset.name,
            run: () =>
                commands.changeInk(commands.ink.copyWith(color: preset.color)),
            checked: ink.color == preset.color,
            preview: Swatch(preset.color),
          ),
        KeyAction(
          'c',
          'Any colour: ${NotePalette.nameOf(ink.color)}',
          run: () => openDraw(at: colour),
          preview: Swatch(ink.color),
        ),
        KeyAction(
          '.',
          'Thicker: ${_points(ink.width)}',
          run: () => commands.stepInkWidth(1),
          also: const <String>[']'],
          stays: true,
        ),
        KeyAction(
          ',',
          'Thinner',
          run: () => commands.stepInkWidth(-1),
          also: const <String>['['],
          stays: true,
        ),
      ]),
      // How the pen's line is drawn, and what the shapes drawn in its ink are
      // filled with: the highlighter has neither.
      KeyGroup(title: 'Line and fill', <KeyAction>[
        KeyAction(
          '-',
          'Line: ${pen.line.label}',
          run: commands.stepInkLine,
          stays: true,
        ),
        KeyAction(
          'f',
          filled == null
              ? 'Fill shapes: no'
              : 'Fill shapes: ${NotePalette.nameOf(filled)}',
          run: () => openDraw(at: fill),
          preview: Swatch(filled),
        ),
        KeyAction(
          'o',
          filled == null
              ? 'Fill strength'
              : 'Fill strength: ${_percent(PageCommands.strengthOf(filled))}',
          run: commands.stepFillStrength,
          stays: true,
          enabled: filled != null,
        ),
      ]),
    ];
  }

  // ------------------------------------------------------------------ text

  /// How the text being typed is set, or that of the text boxes picked.
  Board _format() {
    final state = _text.state;
    final can = _text.hasTarget;
    Sample mark(String key, MarkKind kind, String label, TextStyle style) =>
        Sample(
          label,
          key: key,
          run: () => _text.toggleMark(kind),
          checked: state.marks.contains(kind),
          after: After.stays,
          look: Text(label, style: style),
        );
    Sample block(String key, TextBlockKind kind, String label, Widget look) =>
        Sample(
          label,
          key: key,
          run: () => _text.toggleBlockKind(kind),
          checked: state.blockKind == kind,
          look: look,
        );
    Text heading(String label, double size) => Text(
      label,
      style: TextStyle(
        fontSize: size,
        height: 1.2,
        fontWeight: FontWeight.w700,
      ),
    );
    return Board(
      'Text',
      <BoardPane>[
        BoardPane('Type', <BoardRow>[
          SlideRow(
            'Size',
            id: 'size',
            enabled: can,
            value: state.fontSize,
            stops: RichTextStyles.pointSizes,
            snaps: true,
            said: _points,
            onSet: _text.setFontSize,
            onStep: (by) => _text.setFontSize(
              PageCommands.stepped(
                RichTextStyles.pointSizes,
                state.fontSize,
                by,
              ),
            ),
            onHeld: _held,
          ),
          SampleRow(
            'Font',
            id: 'font',
            key: 'f',
            onKey: () => unawaited(_chooseFont(state.font)),
            goes: false,
            after: After.done,
            enabled: can,
            samples: _fonts(state.font),
          ),
          SampleRow(
            'Marks',
            id: 'marks',
            reach: true,
            many: true,
            enabled: can && !state.inFormula,
            samples: <Sample>[
              mark(
                'b',
                MarkKind.bold,
                'Bold',
                const TextStyle(fontWeight: FontWeight.w700),
              ),
              mark(
                'i',
                MarkKind.italic,
                'Italic',
                const TextStyle(fontStyle: FontStyle.italic),
              ),
              mark(
                'u',
                MarkKind.underline,
                'Underline',
                const TextStyle(decoration: TextDecoration.underline),
              ),
              mark(
                's',
                MarkKind.strikethrough,
                'Strikethrough',
                const TextStyle(decoration: TextDecoration.lineThrough),
              ),
              mark('c', MarkKind.code, 'Code', _codeLook),
            ],
          ),
        ], aside: state.font ?? 'The page’s own'),
        BoardPane('Colour', share: 1.2, <BoardRow>[
          _colours(
            'Text',
            id: colour,
            key: 't',
            current: state.textColor,
            noneLabel: 'Automatic (black)',
            offersInverse: true,
            onPicked: _text.setTextColor,
            enabled: can,
          ),
          _colours(
            'Highlight',
            id: 'highlight',
            key: 'h',
            current: state.highlight,
            noneLabel: 'No highlight',
            seen: (color) =>
                InkPainter.onWhite(RichTextStyles.highlightFor(color))
                    .toARGB32(),
            onPicked: (color) => _text.setHighlight(
              color == null ? null : RichTextStyles.highlightFor(color),
            ),
            enabled: can,
          ),
        ]),
        BoardPane('Paragraph', share: 1.05, <BoardRow>[
          SampleRow(
            'Style',
            id: 'style',
            reach: true,
            enabled: can,
            samples: <Sample>[
              block(
                '0',
                TextBlockKind.paragraph,
                'Normal',
                const Text('Normal'),
              ),
              block(
                '1',
                TextBlockKind.heading1,
                'Heading 1',
                heading('Heading 1', 18),
              ),
              block(
                '2',
                TextBlockKind.heading2,
                'Heading 2',
                heading('Heading 2', 16),
              ),
              block(
                '3',
                TextBlockKind.heading3,
                'Heading 3',
                heading('Heading 3', 14),
              ),
              block(
                'q',
                TextBlockKind.quote,
                'Quote',
                const Text(
                  'Quote',
                  style: TextStyle(fontStyle: FontStyle.italic),
                ),
              ),
              block(
                'C',
                TextBlockKind.code,
                'Code block',
                Text('Code block', style: _codeLook),
              ),
            ],
          ),
          SampleRow(
            'List',
            id: 'list',
            reach: true,
            enabled: can,
            samples: <Sample>[
              block(
                'l',
                TextBlockKind.bulleted,
                'Bullets',
                const Text('•  Bullets'),
              ),
              block(
                'n',
                TextBlockKind.numbered,
                'Numbering',
                const Text('1.  Numbers'),
              ),
              block(
                'x',
                TextBlockKind.todo,
                'To-do',
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[_Box(), SizedBox(width: 7), Text('To-do')],
                ),
              ),
            ],
          ),
          SampleRow(
            'Indent',
            id: 'indent',
            reach: true,
            many: true,
            enabled: can,
            onStep: _text.indent,
            samples: <Sample>[
              Sample(
                'Outdent',
                key: '<',
                run: () => _text.indent(-1),
                after: After.stays,
                look: const Text('‹  Less'),
              ),
              Sample(
                'Indent',
                key: '>',
                run: () => _text.indent(1),
                after: After.stays,
                look: const Text('More  ›'),
              ),
            ],
          ),
        ]),
      ],
      start: 'size',
      keys: <String, BoardKey>{
        // Its letter before k went from row to row, and still so at first.
        if (can)
          'k': (
            run: () => _text.toggleBlockKind(TextBlockKind.code),
            after: After.done,
          ),
      },
      tips: const <String>[
        'b i u …  as named',
        _toRow,
        _along,
        _digits,
        'Enter  back to the text',
      ],
    );
  }

  static const TextStyle _codeLook = TextStyle(
    fontFamily: Lettering.mono,
    fontSize: Lettering.code,
  );

  /// A few typefaces, each in itself, and the way to all of them.
  List<Sample> _fonts(String? current) {
    final offered = <String?>[
      null,
      PageTypefaces.current,
      'Libertinus Serif',
      Typefaces.sourceCode,
    ];
    if (!offered.contains(current)) offered.add(current);
    return <Sample>[
      for (final (index, family) in offered.indexed)
        Sample(
          family ?? 'The page’s own',
          key: '${index + 1}',
          run: () => _text.setFont(family),
          checked: family == current,
          look: Text(
            family == null ? 'Default' : family.split(' ').take(2).join(' '),
            style: family == null
                ? null
                : TextStyle(
                    fontFamily: family,
                    fontFamilyFallback: RichTextStyles.typefacesFor(family),
                  ),
          ),
        ),
      Sample(
        'Any typeface …',
        key: 'f',
        run: () => unawaited(_chooseFont(current)),
        stepped: false,
        look: const Text('All …'),
      ),
    ];
  }

  /// Asks for a typeface by a few letters of its name: the page's own,
  /// those the app brings and those on this computer, each named in itself.
  Future<void> _chooseFont(String? current) => showChooser(
    context,
    titleFor: (_) => 'Typeface',
    choicesFor: (ref, typed) {
      final installed = ref.watch(installedTypefacesProvider).value;
      final families = <String?>[
        null,
        ...Typefaces.bundled,
        for (final family in installed ?? Typefaces.common)
          if (!Typefaces.bundled.contains(family)) family,
      ];
      final query = typed.trim();
      return <Choice>[
        for (final family in families)
          if (query.isEmpty || fuzzyScore(query, family ?? 'Default') != null)
            Choice(
              title: family ?? 'Default',
              detail: family == null ? 'The page’s own' : null,
              hint: family == current ? 'In use' : null,
              titleStyle: family == null
                  ? null
                  : TextStyle(
                      fontFamily: family,
                      fontFamilyFallback: RichTextStyles.typefacesFor(family),
                    ),
              run: () => _text.setFont(family),
            ),
      ];
    },
  );

  // ------------------------------------------------------------------ view

  /// How far in and out the slider goes: twice as large from each to the next.
  static const List<double> _zooms = <double>[0.25, 0.5, 1, 2, 4];

  /// The zoom, what the page is shown as and set in, and what is shown with it.
  Board _view() {
    final zoom = _canvas.viewport.zoom;
    final sheets = _canvas.document.canvas.sheetsShown;
    final face = _canvas.document.canvas.typeface;
    void run(AppCommand command) =>
        ref.read(commandHandlersProvider).run(command);

    /// Something that is on or off, which [key] turns the other way.
    SampleRow turned(
      String name, {
      required String key,
      required bool on,
      required VoidCallback turn,
      required Widget offLook,
      required Widget onLook,
      String offLabel = 'Off',
      String onLabel = 'On',
    }) => SampleRow(
      name,
      id: key,
      key: key,
      onKey: turn,
      goes: false,
      after: After.done,
      samples: <Sample>[
        for (final each in <bool>[false, true])
          Sample(
            each ? onLabel : offLabel,
            key: each ? '2' : '1',
            run: () {
              if (each != on) turn();
            },
            checked: each == on,
            look: each ? onLook : offLook,
          ),
      ],
    );

    Widget pictured(int sheets, String words) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: 16,
          height: 22,
          child: Column(
            spacing: 2,
            children: <Widget>[
              for (var i = 0; i < sheets; i++)
                const Expanded(
                  child: ColoredBox(
                    color: PaperPalette.paper,
                    child: SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 7),
        Text(words),
      ],
    );
    return Board(
      'View',
      <BoardPane>[
        BoardPane('Zoom', <BoardRow>[
          SlideRow(
            'Zoom',
            id: 'zoom',
            value: zoom,
            stops: _zooms,
            said: _percent,
            onSet: (to) => _canvas.zoomAtCenter(
              (to * 20).round() / 20 / _canvas.viewport.zoom,
            ),
            onStep: (by) => by > 0 ? commands.onZoomIn() : commands.onZoomOut(),
            written: ', .',
          ),
          SampleRow(
            'To',
            id: 'to',
            reach: true,
            samples: <Sample>[
              Sample(
                'Actual size',
                key: '0',
                run: commands.onActualSize,
                checked: (zoom - 1).abs() < 0.001,
                look: const Text('Actual size'),
              ),
              Sample(
                'Fit page',
                key: 'f',
                run: commands.onFitPage,
                look: const Text('The whole page'),
              ),
            ],
          ),
        ], aside: _percent(zoom)),
        BoardPane('Page', <BoardRow>[
          turned(
            'Shown as',
            key: 'l',
            on: _canvas.fold != null,
            turn: () => run(AppCommand.pageLayout),
            offLabel: 'One paper',
            onLabel: 'Sheets',
            offLook: pictured(1, 'One paper'),
            onLook: pictured(2, 'Sheets'),
          ),
          if (sheets != null) _papers(sheets),
          turned(
            'Set in',
            key: 't',
            on: face == PageTypefaces.current,
            turn: () => run(AppCommand.pageTypeface),
            offLabel: PageTypefaces.unsaid,
            onLabel: PageTypefaces.current,
            offLook: const Text(
              PageTypefaces.unsaid,
              style: TextStyle(fontFamily: PageTypefaces.unsaid),
            ),
            onLook: const Text(
              PageTypefaces.current,
              style: TextStyle(fontFamily: PageTypefaces.current),
            ),
          ),
        ], aside: sheets == null ? null : 'Sheet ${_canvas.currentSheet + 1}'),
        BoardPane('Beside it', <BoardRow>[
          turned(
            'Preview',
            key: 'p',
            on: ref.read(minimapProvider),
            turn: ref.read(minimapProvider.notifier).toggle,
            offLook: const Text('Off'),
            onLook: const Text('The page drawn small'),
            onLabel: 'The page drawn small',
          ),
          turned(
            'Agents',
            key: 'a',
            on: ref.read(agentOverlayProvider),
            turn: ref.read(agentOverlayProvider.notifier).toggle,
            offLook: const Text('Off'),
            onLook: const Text('What they changed'),
            onLabel: 'What agents changed',
          ),
        ]),
      ],
      start: 'zoom',
      keys: <String, BoardKey>{
        for (final key in <String>['+', '='])
          key: (run: commands.onZoomIn, after: After.stays),
        '-': (run: commands.onZoomOut, after: After.stays),
      },
      tips: const <String>['+ -  in and out', _toRow, _along, _digits],
    );
  }

  /// What the sheet in view is printed with, and the way to print every sheet so.
  SampleRow _papers(Sheets sheets) {
    final sheet = math.min(_canvas.currentSheet, sheets.count - 1);
    final current = sheets.templates[sheet];
    return SampleRow(
      'Paper',
      id: 'paper',
      key: 'r',
      samples: <Sample>[
        for (final template in SheetTemplate.values)
          Sample(
            template.label,
            key: '${template.index + 1}',
            run: () => _canvas.setSheetTemplate(template, sheet: sheet),
            checked: template == current,
            look: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SheetThumbnail(template: template, width: 16),
                const SizedBox(width: 7),
                Text(template.label),
              ],
            ),
          ),
        Sample(
          '${current.label} on every sheet',
          key: 'e',
          run: () => _canvas.setSheetTemplate(current),
          enabled: sheets.templates.any((each) => each != current),
          stepped: false,
          look: const Text('On every sheet'),
        ),
      ],
    );
  }
}

/// A box to tick.
class _Box extends StatelessWidget {
  const _Box();

  @override
  Widget build(BuildContext context) => Container(
    width: 13,
    height: 13,
    decoration: BoxDecoration(
      border: Border.all(
        color: IconTheme.of(context).color ?? Palette.quiet,
        width: 1.4,
      ),
      borderRadius: Corners.mark,
    ),
  );
}
