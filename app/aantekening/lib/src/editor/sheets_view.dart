/// The sheets of the page in the layer, each drawn whole: the page goes to the
/// one the cursor is on, which can be moved among the others, printed otherwise
/// and deleted, and another added after it.
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../files/page_picture.dart';
import '../layer/film.dart';
import '../layer/layer.dart';
import '../modes/mode_keys.dart';
import '../providers.dart';

/// What can be done to the sheets of a page, each by its place among them.
typedef SheetWork = ({
  Future<void> Function(int after) add,
  ValueChanged<int> delete,
  KeyLayer Function(int sheet) paper,
});

/// Opens the sheets of the page [pageId], which [canvas] shows, in the layer,
/// on the one in view.
void showSheets(
  WidgetRef ref, {
  required CanvasController canvas,
  required String pageId,
  required SheetWork work,
}) {
  final layer = ref.read(layerProvider.notifier);
  final before = canvas.viewport;
  layer.open(
    ViewPlace(
      'Sheets',
      pressed: layer.openedBy('s'),
      builder: (place) =>
          SheetsView(place: place, canvas: canvas, pageId: pageId, work: work),
      onLeft: () => canvas.viewport = before,
    ),
  );
}

class SheetsView extends ConsumerStatefulWidget {
  const SheetsView({
    required this.place,
    required this.canvas,
    required this.pageId,
    required this.work,
    super.key,
  });

  final ViewPlace place;
  final CanvasController canvas;
  final String pageId;
  final SheetWork work;

  @override
  ConsumerState<SheetsView> createState() => _SheetsViewState();
}

class _SheetsViewState extends ConsumerState<SheetsView>
    with FilmCursor<SheetsView> {
  /// How wide an upright sheet is drawn; one that lies is as much wider as it
  /// is on paper.
  static const double _wide = 132;

  /// The sheet that was in view as this opened, which the cursor starts on.
  late final int _first = _canvas.currentSheet;

  /// The sheets drawn, by what is on them: one moved is not drawn again.
  final Map<String, ui.Image> _drawn = <String, ui.Image>{};
  final Set<String> _drawing = <String>{};

  CanvasController get _canvas => widget.canvas;
  Sheets? get _sheets => _canvas.document.canvas.sheetsShown;
  int get _count => _sheets?.count ?? 0;

  /// The sheet the cursor is on.
  int get _on => int.parse(at ?? '0');

  @override
  void initState() {
    super.initState();
    _canvas.contents.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _canvas.contents.removeListener(_changed);
    for (final image in _drawn.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  ViewPlace get place => widget.place;

  @override
  List<String> get order => <String>[for (var i = 0; i < _count; i++) '$i'];

  @override
  String? get start => _count == 0 ? null : '${_first.clamp(0, _count - 1)}';

  @override
  void looked(String id) {
    final sheets = _sheets;
    if (sheets == null) return;
    final band = sheets.bandOf(int.parse(id));
    // Its head at the head of the view, whichever way one comes to it.
    _canvas
      ..reveal(band)
      ..reveal(Aabb(band.left, band.top, band.right, band.top + 1));
  }

  @override
  KeyLayer get keys => KeyLayer.of('Sheets', <KeyAction>[
    ...along('the sheets'),
    KeyAction(ModeKey.enter, 'go there', run: _go),
    KeyAction(
      'J',
      'move it',
      written: 'J K',
      run: () => _move(1),
      also: const <String>['L'],
      counted: true,
    ),
    KeyAction(
      'K',
      'move it back',
      run: () => _move(-1),
      also: const <String>['H'],
      counted: true,
      listed: false,
    ),
    KeyAction('a', 'add one after it', run: () => unawaited(_add())),
    KeyAction('p', 'its paper', layer: () => widget.work.paper(_on)),
    KeyAction(
      'd',
      'delete it',
      run: _delete,
      also: const <String>['x', ModeKey.delete],
      enabled: _count > 1,
    ),
    KeyAction('u', 'undo', run: _canvas.undo, enabled: _canvas.canUndo),
  ]);

  void _go() {
    looked('$_on');
    ref.read(layerProvider.notifier).close();
  }

  void _move(int by) {
    final from = _on;
    final to = from + by;
    if (to < 0 || to >= _count) return;
    _canvas.moveSheet(from, to);
    cursor
      ..put('$to')
      ..show();
  }

  void _delete() {
    if (_count < 2) return;
    final sheet = _on;
    // What comes next takes its place; the last leaves the one before it.
    if (sheet == _count - 1) cursor.put('${sheet - 1}');
    widget.work.delete(sheet);
    looked('$_on');
  }

  Future<void> _add() async {
    final count = _count;
    final layer = ref.read(layerProvider.notifier);
    await widget.work.add(_on);
    // It is there to be written on.
    if (mounted && _count > count) layer.close();
  }

  // ---------------------------------------------------------------- pictures

  /// What tells the sheets apart by what is on them, for each of them.
  List<String> _signatures(Sheets sheets) {
    final on = <StringBuffer>[
      for (var i = 0; i < sheets.count; i++)
        StringBuffer(
          '${i == 0 ? 'title ' : ''}${sheets.templates[i].name} '
          '${sheets.orientationOf(i).name}',
        ),
    ];
    for (final element in _canvas.document.elements) {
      if (element is InkElement) {
        for (final stroke in element.strokes) {
          on[sheets.sheetAt(stroke.bounds.centerY)].write(
            ' ${element.id}:${stroke.points.length}',
          );
        }
      } else {
        on[sheets.sheetAt(element.bounds.centerY)].write(' ${element.id}');
      }
    }
    return <String>[for (final each in on) '$each'];
  }

  /// Draws [sheet], which is [signature], unless it is there or coming.
  void _draw(int sheet, String signature) {
    if (_drawn.containsKey(signature) || !_drawing.add(signature)) return;
    final document = _canvas.document;
    unawaited(
      ref.read(pagePicturesProvider).inTurn(() => mounted, () async {
        try {
          final store = await ref.read(storeProvider.future);
          final page = await store.pages.findPage(widget.pageId);
          if (page == null) return;
          final band = document.canvas.sheetsShown!.bandOf(sheet);
          final image = await partOfPage(
            store,
            page,
            document,
            region: band,
            width: (_widthOf(document.canvas.sheetsShown!, sheet) * 2).round(),
            sheet: sheet,
          );
          if (!mounted) return image.dispose();
          setState(() => _drawn[signature] = image);
        } on Object {
          // One that cannot be drawn is paper with nothing on it.
        } finally {
          _drawing.remove(signature);
        }
      }),
    );
  }

  static double _widthOf(Sheets sheets, int sheet) =>
      sheets.orientationOf(sheet) == SheetOrientation.portrait
      ? _wide
      : _wide * sheets.widthOf(sheet) / sheets.heightOf(sheet);

  @override
  Widget build(BuildContext context) {
    final sheets = _sheets;
    takeKeys();
    place.says(tips: ViewKeys.tipsOf(keys));
    if (sheets == null) return const SizedBox.shrink();
    final signatures = _signatures(sheets);
    return framed(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LayerButtons(<(String, VoidCallback)>[
            ('Add a sheet', () => unawaited(_add())),
            (
              'Paper',
              () => openKeyLayer(
                context,
                pressed: 'p',
                layer: () => widget.work.paper(_on),
                atOnce: true,
              ),
            ),
            if (sheets.count > 1) ('Delete', _delete),
          ]),
          Film(
            parts: <FilmPart>[
              (
                title: 'Sheets of this page',
                aside: '${sheets.count}',
                cards: <FilmCard>[
                  for (var i = 0; i < sheets.count; i++)
                    _card(sheets, i, signatures[i]),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  FilmCard _card(Sheets sheets, int sheet, String signature) => FilmCard(
    id: '$sheet',
    title: 'Sheet ${sheet + 1}',
    note: sheets.templates[sheet].label,
    starts: '$sheet' == start,
    width: _widthOf(sheets, sheet) + FilmCard.around,
    shape: sheets.heightOf(sheet) / sheets.widthOf(sheet),
    onEnter: () {
      cursor.put('$sheet');
      _go();
    },
    picture: OnceSeen(
      builder: (context, {required seen}) {
        if (seen) _draw(sheet, signature);
        return ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: switch (_drawn[signature]) {
            final image? => RawImage(image: image, fit: BoxFit.fill),
            // Its paper, until what is on it is drawn.
            null => SheetThumbnail(
              template: sheets.templates[sheet],
              size: sheets.size,
              orientation: sheets.orientationOf(sheet),
            ),
          },
        );
      },
    ),
  );
}
