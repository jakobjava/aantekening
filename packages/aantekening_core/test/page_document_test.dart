import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:test/test.dart';

const int _now = 1758000000000;

TextElement _text(String id, String body, {double x = 0, double y = 0}) =>
    TextElement(
      id: id,
      frame: Frame(x: x, y: y, width: 200, height: 40),
      createdAt: _now,
      updatedAt: _now,
      blocks: <TextBlock>[TextBlock.plain(body)],
    );

void main() {
  group('PageDocument serialization', () {
    test('round-trips every element type', () {
      final document = PageDocument(
        id: 'PAGE01',
        revision: 7,
        canvas: const CanvasSettings(
          background: PageBackground(
            kind: PageBackgroundKind.grid,
            spacing: 32,
          ),
          paperWidth: 816,
        ),
        elements: <NoteElement>[
          const TextElement(
            id: 'el_text',
            frame: Frame(x: 10, y: 20, width: 300, height: 120),
            createdAt: _now,
            updatedAt: _now,
            blocks: <TextBlock>[
              TextBlock(
                kind: TextBlockKind.heading1,
                runs: <TextRun>[TextRun('Chapter', TextMarks(bold: true))],
              ),
              TextBlock(
                kind: TextBlockKind.todo,
                checked: true,
                indent: 1,
                runs: <TextRun>[TextRun('review proofs')],
              ),
            ],
          ),
          InkElement(
            id: 'el_ink',
            frame: const Frame(x: 0, y: 0, width: 100, height: 100),
            createdAt: _now,
            updatedAt: _now,
            strokes: <InkStroke>[
              InkStroke.fromPoints(
                tool: InkTool.highlighter,
                color: 0x80FFEE00,
                width: 12,
                xs: <double>[0, 10, 20],
                ys: <double>[0, 5, 0],
                pressures: <double>[0.4, 0.9, 0.5],
              ),
            ],
          ),
          const ImageElement(
            id: 'el_image',
            frame: Frame(x: 0, y: 200, width: 400, height: 300),
            createdAt: _now,
            updatedAt: _now,
            assetId: 'asset_a',
            fit: MediaFit.cover,
            altText: 'a diagram',
          ),
          const PdfElement(
            id: 'el_pdf',
            frame: Frame(x: 500, y: 0, width: 612, height: 792),
            createdAt: _now,
            updatedAt: _now,
            assetId: 'asset_b',
            pageIndex: 3,
            extractedText: 'lecture notes',
          ),
        ],
      );

      final restored = PageDocument.decode(document.encode());

      expect(restored.id, document.id);
      expect(restored.revision, 7);
      expect(restored.canvas.paperWidth, 816);
      expect(restored.canvas.background.kind, PageBackgroundKind.grid);
      expect(restored.elements.map((e) => e.type).toList(), <String>[
        'text',
        'ink',
        'image',
        'pdf',
      ]);

      final text = restored.elementById('el_text')! as TextElement;
      expect(text.blocks.first.runs.first.marks.bold, isTrue);
      expect(text.blocks[1].kind, TextBlockKind.todo);
      expect(text.blocks[1].checked, isTrue);
      expect(text.blocks[1].indent, 1);

      final ink = restored.elementById('el_ink')! as InkElement;
      expect(ink.strokes.single.pointCount, 3);
      expect(ink.strokes.single.tool, InkTool.highlighter);
      expect(ink.strokes.single.pressureAt(1), closeTo(0.9, 1e-6));
    });

    test('says what it is set in, unless it is of before pages did', () {
      final made = PageDocument.empty(id: 'NEW');
      expect(made.canvas.typeface, PageTypefaces.current);
      expect(made.encode(), contains('"typeface":"Source Sans 3"'));
      expect(
        PageDocument.decode(made.encode()).canvas.typeface,
        PageTypefaces.current,
      );

      final older = PageDocument.fromJson(<String, Object?>{
        'id': 'OLD',
        'canvas': <String, Object?>{'layout': 'canvas'},
        'elements': <Object?>[],
      });
      expect(older.canvas.typeface, 'Libertinus Sans');
      expect(
        older.encode(),
        isNot(contains('typeface')),
        reason: 'written as it always was',
      );
      expect(
        older.canvas.copyWith(layout: NoteLayout.pages).typeface,
        older.canvas.typeface,
      );
    });

    test('reads a formula, a table or a group on the page by itself, from '
        'before text boxes held them, as what holds them now', () {
      Map<String, Object?> element(
        String type,
        Map<String, Object?> rest,
      ) => <String, Object?>{
        'id': 'el_$type',
        'type': type,
        'frame': const Frame(x: 100, y: 200, width: 300, height: 60).toJson(),
        'createdAt': _now,
        'updatedAt': _now,
        ...rest,
      };
      final document = PageDocument.fromJson(<String, Object?>{
        'id': 'PAGE03',
        'canvas': CanvasSettings.defaults.toJson(),
        'elements': <Object?>[
          element('math', <String, Object?>{
            'source': r'\frac{a}{b}',
            'mode': 'latex',
          }),
          element('table', <String, Object?>{
            'columnWidths': <double>[150, 90],
            'rows': <Object?>[
              <Object?>[
                TextBlock.plain('n').toJson(),
                TextBlock.plain('f').toJson(),
              ],
              <Object?>[
                TextBlock.plain('1').toJson(),
                TextBlock.plain('1').toJson(),
              ],
            ],
          }),
          element('group', <String, Object?>{
            'childIds': <String>['el_math'],
          }),
        ],
      });

      expect(document.elements.map((e) => e.id), <String>[
        'el_math',
        'el_table',
      ], reason: 'a group held nothing of its own');
      final formula = document.elementById('el_math')! as TextElement;
      expect(
        formula.blocks.single.runs.single,
        const TextRun.math(r'\frac{a}{b}', MathMode.latex),
      );
      expect(formula.frame.x, lessThan(100), reason: 'its text where it was');
      final table = document.elementById('el_table')! as TextElement;
      expect(table.blocks.map((b) => b.plainText), <String>[
        'n',
        'f',
        '1',
        '1',
      ]);
      expect(table.blocks[3].cell, const TableCell(1, 1, width: 90));
    });

    test('skips unknown element types instead of failing the whole page', () {
      final json = <String, Object?>{
        'formatVersion': 99,
        'id': 'PAGE02',
        'revision': 1,
        'canvas': CanvasSettings.defaults.toJson(),
        'elements': <Object?>[
          _text('el_keep', 'kept').toJson(),
          <String, Object?>{'id': 'el_future', 'type': 'hologram'},
        ],
      };

      final restored = PageDocument.fromJson(json);

      expect(restored.elements.map((e) => e.id), <String>['el_keep']);
    });

    test('reports malformed JSON as a page format error', () {
      expect(
        () => PageDocument.decode('not json'),
        throwsA(isA<PageFormatException>()),
      );
      expect(
        () => PageDocument.decode('[1,2,3]'),
        throwsA(isA<PageFormatException>()),
      );
    });

    test('tolerates a truncated ink sample tuple', () {
      final stroke = InkStroke.fromJson(<String, Object?>{
        'tool': 'pen',
        'color': 0xFF000000,
        'width': 2.0,
        // Seven values: one complete tuple plus a torn second one.
        'points': <double>[0, 0, 1, 0, 5, 5, 1],
      });
      expect(stroke.pointCount, 1);
    });

    test('writes again a page read with a number too large for a double', () {
      // Read as infinity, which no JSON can hold.
      final page = PageDocument.decode(
        '{"id":"PAGE11","elements":[{"type":"ink","id":"i",'
        '"frame":{"x":1e999,"y":0,"width":-1e999,"height":10},'
        '"strokes":[{"tool":"pen","width":1e999,"points":[1e999,0,1,0]}]}]}',
      );

      final again = PageDocument.decode(page.encode());
      expect(again.elements.single.frame.x.isFinite, isTrue);
      expect(
        PageDocument.decode(
          '{"id":"PAGE12","elements":[{"type":"table","id":"t",'
          '"frame":{"x":0,"y":0,"width":10,"height":10},'
          '"columnWidths":[1e999,40]}]}',
        ).encode(),
        isNotEmpty,
      );
      expect(again.elements.single.frame.width.isFinite, isTrue);
    });

    test('writes again ink read with a point too far out to hold', () {
      final stroke = InkStroke.fromJson(<String, Object?>{
        'tool': 'pen',
        'color': 0xFF000000,
        'width': 2.0,
        'points': <double>[1e308, -1e308, 1, 0],
      });
      expect(stroke.points.every((value) => value.isFinite), isTrue);
      expect(stroke.xAt(0), greaterThan(1e38));
      expect(stroke.yAt(0), lessThan(-1e38));
      final written = StringBuffer();
      stroke.writeJson(written);
      expect(jsonDecode(written.toString()), jsonDecode(jsonEncode(stroke)));
    });

    test('keeps the width a box that fits its text wraps at', () {
      final document = PageDocument(
        id: 'PAGE01',
        elements: <NoteElement>[
          const TextElement(
            id: 'box',
            frame: Frame(x: 0, y: 0, width: 80, height: 40),
            createdAt: _now,
            updatedAt: _now,
            autoWidth: true,
            widthLimit: 312,
          ),
        ],
      );
      final box =
          PageDocument.decode(document.encode()).elements.single as TextElement;
      expect(box.autoWidth, isTrue);
      expect(box.widthLimit, 312);
    });

    test('renames the assets a page shows, and leaves its handwriting', () {
      final ink = InkElement(
        id: 'ink',
        frame: const Frame(x: 0, y: 0, width: 10, height: 10),
        createdAt: _now,
        updatedAt: _now,
      );
      final document = PageDocument(
        id: 'PAGE01',
        elements: <NoteElement>[
          ink,
          const ImageElement(
            id: 'picture',
            frame: Frame(x: 0, y: 20, width: 40, height: 30),
            createdAt: _now,
            updatedAt: _now,
            assetId: 'old',
          ),
        ],
      );
      final renamed = document.withAssetsRenamed(<String, String>{
        'old': 'new',
      });
      expect(renamed.referencedAssetIds, <String>{'new'});
      expect(renamed.elements.first, same(ink));
    });

    test('leaves as it is what names none of the assets renamed', () {
      const other = ImageElement(
        id: 'other',
        frame: Frame(x: 0, y: 0, width: 40, height: 30),
        createdAt: _now,
        updatedAt: _now,
        assetId: 'kept',
      );
      final document = PageDocument(
        id: 'PAGE01',
        elements: <NoteElement>[
          other,
          TextElement(
            id: 'text',
            frame: const Frame(x: 0, y: 40, width: 40, height: 30),
            createdAt: _now,
            updatedAt: _now,
            blocks: <TextBlock>[
              TextBlock.plain('above'),
              const TextBlock.embedded(
                BlockEmbed(
                  kind: EmbedKind.image,
                  assetId: 'old',
                  width: 10,
                  height: 10,
                ),
              ),
            ],
          ),
        ],
      );

      expect(
        document.withAssetsRenamed(<String, String>{'gone': 'new'}),
        same(document),
      );
      final renamed = document.withAssetsRenamed(<String, String>{
        'old': 'new',
      });
      expect(renamed.elements.first, same(other));
      expect(renamed.referencedAssetIds, <String>{'kept', 'new'});
    });

    test('writes handwriting as its JSON does, whatever the numbers', () {
      final random = math.Random(7);
      final values = <double>[
        0,
        -0.001,
        0.004,
        0.005,
        0.05,
        0.5,
        1,
        -1,
        12.3,
        -12.34,
        100.1,
        99.995,
        1e-9,
        123456.78,
        -98765.43,
        1e14,
        3.14159,
        0.66,
        4291.91,
        for (var i = 0; i < 2000; i++) (random.nextDouble() - 0.3) * 20000,
      ];
      final stroke = InkStroke(
        tool: InkTool.pencil,
        color: 0xFF112233,
        width: 1.3228347898468258,
        points: Float32List.fromList(values),
      );
      final element = InkElement(
        id: 'ink',
        frame: const Frame(x: 1, y: 2, width: 3, height: 4),
        createdAt: _now,
        updatedAt: _now,
        z: 2,
      ).withStrokes(<InkStroke>[stroke, stroke]);
      expect(element.encode(), jsonEncode(element.toJson()));
    });

    test('encodes as its JSON does, after an edit too', () {
      final document = PageDocument(
        id: 'PAGE01',
        revision: 3,
        elements: <NoteElement>[_text('a', 'one'), _text('b', 'two', y: 60)],
      );
      expect(document.encode(), jsonEncode(document.toJson()));

      final edited = document
          .withElementReplaced(_text('b', 'three', y: 60))
          .withElementAdded(_text('c', 'four', y: 120));
      expect(edited.encode(), jsonEncode(edited.toJson()));
      expect(document.encode(), jsonEncode(document.toJson()));
    });
  });

  group('PageDocument editing', () {
    test('adding an element puts it on top and bumps the revision', () {
      final page = PageDocument.empty(id: 'PAGE03')
          .withElementAdded(_text('a', 'first'))
          .withElementAdded(_text('b', 'second'));

      expect(page.revision, 2);
      expect(page.elements.last.z, page.topZ);
      expect(page.elements.first.z, lessThan(page.elements.last.z));
    });

    test('replacing an absent element is a no-op', () {
      final page = PageDocument.empty(id: 'PAGE04')
          .withElementAdded(_text('a', 'first'));
      final same = page.withElementReplaced(_text('ghost', 'nope'));

      expect(identical(same, page), isTrue);
      expect(same.revision, page.revision);
    });

    test('removing elements drops them and bumps the revision once', () {
      final page = PageDocument.empty(id: 'PAGE05')
          .withElementAdded(_text('a', 'first'))
          .withElementAdded(_text('b', 'second'));

      final trimmed = page.withElementsRemoved(<String>{'a', 'missing'});

      expect(trimmed.elements.map((e) => e.id), <String>['b']);
      expect(trimmed.revision, page.revision + 1);
      expect(
        identical(page.withElementsRemoved(const <String>{}), page),
        isTrue,
      );
    });

    test('content beyond the top or left edge moves onto the page', () {
      final page = PageDocument.empty(id: 'PAGE07')
          .withElementAdded(_text('left', 'a', x: -30, y: 50))
          .withElementAdded(_text('high', 'b', x: 40, y: -10));

      final moved = page.withContentOnPage();

      expect(moved.contentBounds.left, 0);
      expect(moved.contentBounds.top, 0);
      // Moved together, so the content keeps its layout.
      expect(moved.elementById('high')!.frame.x, 70);
      expect(moved.elementById('left')!.frame.y, 60);
    });

    test('a page whose content is on it is left as it is', () {
      final page = PageDocument.empty(id: 'PAGE08')
          .withElementAdded(_text('a', 'first', y: 12));

      expect(identical(page.withContentOnPage(), page), isTrue);
    });
  });

  group('PageDocument indexing', () {
    test('extracts text from every element that carries any', () {
      final page = PageDocument(
        id: 'PAGE07',
        elements: <NoteElement>[
          _text('t', 'integral of x'),
          const TextElement(
            id: 'm',
            frame: Frame(x: 0, y: 0, width: 10, height: 10),
            createdAt: _now,
            updatedAt: _now,
            blocks: <TextBlock>[
              TextBlock(
                runs: <TextRun>[TextRun.math(r'\int x \, dx', MathMode.latex)],
              ),
            ],
          ),
          const PdfElement(
            id: 'p',
            frame: Frame(x: 0, y: 0, width: 10, height: 10),
            createdAt: _now,
            updatedAt: _now,
            assetId: 'asset',
            pageIndex: 0,
            extractedText: 'fundamental theorem',
          ),
        ],
      );

      final text = page.extractSearchText();

      expect(text, contains('integral of x'));
      expect(text, contains(r'\int x'));
      expect(text, contains('fundamental theorem'));
    });

    test('collects every referenced asset for garbage collection', () {
      final page = PageDocument(
        id: 'PAGE08',
        elements: <NoteElement>[
          const ImageElement(
            id: 'i',
            frame: Frame(x: 0, y: 0, width: 10, height: 10),
            createdAt: _now,
            updatedAt: _now,
            assetId: 'shared',
          ),
          const PdfElement(
            id: 'p',
            frame: Frame(x: 0, y: 0, width: 10, height: 10),
            createdAt: _now,
            updatedAt: _now,
            assetId: 'shared',
            pageIndex: 1,
          ),
        ],
      );

      expect(page.referencedAssetIds, <String>{'shared'});
    });

    test('names no asset for a picture or printout that names none', () {
      final page = PageDocument.decode(
        jsonEncode(<String, Object?>{
          'id': 'PAGE10',
          'elements': <Object?>[
            <String, Object?>{
              'type': 'image',
              'id': 'i',
              'frame': <String, Object?>{'x': 0, 'y': 0, 'w': 10, 'h': 10},
            },
            <String, Object?>{
              'type': 'pdf',
              'id': 'p',
              'frame': <String, Object?>{'x': 0, 'y': 0, 'w': 10, 'h': 10},
            },
          ],
        }),
      );

      expect(page.elements, hasLength(2));
      expect(page.referencedAssetIds, isEmpty);
    });

    test('content bounds cover every element', () {
      final page = PageDocument(
        id: 'PAGE09',
        elements: <NoteElement>[
          _text('a', 'x'),
          _text('b', 'y', x: 500, y: 300),
        ],
      );

      final bounds = page.contentBounds;
      expect(bounds.left, 0);
      expect(bounds.right, 700);
      expect(bounds.bottom, 340);
    });
  });

  group('InkElement', () {
    test('bounds track the strokes, not the declared frame', () {
      final element = InkElement(
        id: 'ink',
        frame: const Frame(x: 0, y: 0, width: 1000, height: 1000),
        createdAt: _now,
        updatedAt: _now,
        strokes: <InkStroke>[
          InkStroke(
            tool: InkTool.pen,
            color: 0xFF000000,
            width: 2,
            points: Float32List.fromList(<double>[0, 0, 1, 0, 10, 10, 1, 0]),
          ),
        ],
      );

      expect(element.bounds.right, lessThan(20));
    });

    test('moved step by step, is where it was moved to in one: its bounds '
        'at once, its strokes when asked for, and as it is written', () {
      final element =
          InkElement(
            id: 'ink',
            frame: const Frame(x: 0, y: 0, width: 0, height: 0),
            createdAt: _now,
            updatedAt: _now,
          ).withStrokes(<InkStroke>[
            InkStroke.fromPoints(
              tool: InkTool.pen,
              color: 0xFF000000,
              width: 2,
              xs: <double>[10, 40, 70],
              ys: <double>[10, 30, 10],
              line: InkLine.dashed,
            ),
            InkStroke.fromPoints(
              tool: InkTool.highlighter,
              color: 0x70FFD60A,
              width: 22,
              xs: <double>[0, 80],
              ys: <double>[50, 50],
            ),
          ]);

      var moved = element;
      for (var step = 0; step < 25; step++) {
        moved = moved.withFrame(moved.frame.translate(2, -1));
      }
      final atOnce = element.withFrame(element.frame.translate(50, -25));

      // One step back to ink that was drawn, however many it was moved in.
      expect(moved.movedFrom!.from, same(element));
      expect(moved.movedFrom!.dx, 50);
      expect(moved.movedFrom!.dy, -25);
      expect(moved.bounds, atOnce.bounds);
      expect(moved.bounds, element.bounds.translate(50, -25));
      expect(moved.strokes, hasLength(2));
      expect(moved.strokes, same(moved.strokes), reason: 'moved once');
      expect(moved.strokes.first.xAt(0), 60);
      expect(moved.strokes.first.yAt(0), -15);
      expect(moved.strokes.first.line, InkLine.dashed);
      expect(moved.strokes.last.tool, InkTool.highlighter);
      expect(moved.encode(), atOnce.encode());
      expect(element.strokes.first.xAt(0), 10, reason: 'left where it was');

      // Changed otherwise, it is ink of its own, moved from nothing.
      expect(moved.copyWith(z: 3).movedFrom, isNull);
      expect(moved.copyWith(z: 3).strokes.first.xAt(0), 60);
      // Resized is not only moved.
      expect(
        moved
            .withFrame(
              Frame(
                x: moved.frame.x,
                y: moved.frame.y,
                width: moved.frame.width * 2,
                height: moved.frame.height,
              ),
            )
            .movedFrom,
        isNull,
      );
    });

    test('moving the frame translates the underlying samples', () {
      final element = InkElement(
        id: 'ink',
        frame: const Frame(x: 0, y: 0, width: 10, height: 10),
        createdAt: _now,
        updatedAt: _now,
        strokes: <InkStroke>[
          InkStroke.fromPoints(
            tool: InkTool.pen,
            color: 0xFF000000,
            width: 2,
            xs: <double>[0, 10],
            ys: <double>[0, 10],
          ),
        ],
      );

      final moved = element.withFrame(element.frame.translate(100, 50));

      expect(moved.strokes.single.xAt(0), closeTo(100, 1e-6));
      expect(moved.strokes.single.yAt(1), closeTo(60, 1e-6));
    });

    test('stroke hit testing respects the eraser radius', () {
      final stroke = InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF000000,
        width: 2,
        xs: <double>[0, 50],
        ys: <double>[0, 0],
      );

      expect(stroke.hitTest(50, 2, 4), isTrue);
      expect(
        stroke.hitTest(25, 1, 4),
        isTrue,
        reason: 'the line between two distant samples is still drawn ink',
      );
      expect(stroke.hitTest(25, 40, 4), isFalse);
    });
  });

  group('copies to paste', () {
    test('are new things, moved, keeping what they hold', () {
      final original = _text('a', 'hello', x: 10, y: 20);
      final copy =
          NoteElement.copiesOf(
                <NoteElement>[original],
                now: _now + 5,
                offset: const Vec2(24, 24),
              ).single
              as TextElement;

      expect(copy.id, isNot(original.id));
      expect(copy.frame.x, 34);
      expect(copy.frame.y, 44);
      expect(copy.createdAt, _now + 5);
      expect(copy.blocks, original.blocks);
    });
  });

  group('a stroke dashed or filled', () {
    InkStroke square({InkLine line = InkLine.solid, int? fill}) =>
        InkStroke.fromPoints(
          tool: InkTool.pen,
          color: 0xFF000000,
          width: 2,
          xs: <double>[0, 100, 100, 0, 0],
          ys: <double>[0, 0, 100, 100, 0],
          line: line,
          fill: fill,
        );

    test('is written with how its line is drawn and what it is filled '
        'with, and read back so, either way it is written', () {
      final stroke = square(line: InkLine.dashed, fill: 0x80D93025);

      final read = InkStroke.fromJson(
        jsonDecode(jsonEncode(stroke)) as Map<String, Object?>,
      );
      expect(read.line, InkLine.dashed);
      expect(read.fill, 0x80D93025);

      final written = StringBuffer();
      stroke.writeJson(written);
      expect(jsonDecode(written.toString()), jsonDecode(jsonEncode(stroke)));
    });

    test('a whole line with no fill is written as strokes always were, and '
        'one written before either is read as that', () {
      final json = square().toJson();
      expect(json.keys, <String>['tool', 'color', 'width', 'points']);

      final read = InkStroke.fromJson(json);
      expect(read.line, InkLine.solid);
      expect(read.fill, isNull);
      // A way of drawing a line this build does not know is a whole line.
      expect(
        InkStroke.fromJson(<String, Object?>{...json, 'line': 'wavy'}).line,
        InkLine.solid,
      );
    });

    test('stays dashed and filled moved, resized and turned', () {
      final stroke = square(line: InkLine.dotted, fill: 0xFF34A853);
      for (final moved in <InkStroke>[
        stroke.translate(10, 10),
        stroke.scale(2, 3),
        stroke.transformed(Affine2D.rotation(0.5)),
      ]) {
        expect(moved.line, InkLine.dotted);
        expect(moved.fill, 0xFF34A853);
      }
    });

    test('filled, is touched anywhere within it; not filled, only on its '
        'line', () {
      expect(square().hitTest(50, 50, 4), isFalse);
      expect(square().hitTest(50, 1, 4), isTrue);
      expect(square(fill: 0x40000000).hitTest(50, 50, 4), isTrue);
      expect(square(fill: 0x40000000).hitTest(150, 50, 4), isFalse);
    });

    test('closes if it ends where it began, as an outline does', () {
      expect(square().isClosed, isTrue);
      final open = InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF000000,
        width: 2,
        xs: <double>[0, 100, 100],
        ys: <double>[0, 0, 100],
      );
      expect(open.isClosed, isFalse);
    });

    test('restyled, keeps what is not changed, and loses its fill only '
        'when told to', () {
      final stroke = square(line: InkLine.dashed, fill: 0xFF34A853);
      final wider = stroke.restyled(width: 5);
      expect(wider.width, 5);
      expect(wider.line, InkLine.dashed);
      expect(wider.fill, 0xFF34A853);
      expect(wider.points, same(stroke.points));
      expect(stroke.restyled(unfilled: true).fill, isNull);
    });
  });
}
