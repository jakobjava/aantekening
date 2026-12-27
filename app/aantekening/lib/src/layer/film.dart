/// Pages side by side in the layer, each drawn small with its name beneath, as
/// one looks along a strip of film: the pages written on lately, the tabs, the
/// sheets of a page, what is in the bin.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../files/page_picture.dart';
import '../look/band.dart';
import '../look/buttons.dart';
import '../look/here.dart';
import '../look/palette.dart';
import '../look/tones.dart';
import '../modes/mode_keys.dart';
import 'field_cursor.dart';
import 'layer.dart';
import 'layer_pane.dart';

/// Something drawn small, its name beneath it and a word on it beneath that.
class FilmCard extends StatelessWidget {
  const FilmCard({
    required this.id,
    required this.title,
    required this.picture,
    required this.onEnter,
    this.note = '',
    this.starts = false,
    this.width = wide,
    this.shape = PagePictures.shape,
    super.key,
  });

  /// The page [pageId], or null for paper with nothing on it.
  FilmCard.page({
    required this.id,
    required String? pageId,
    required this.title,
    required this.onEnter,
    this.note = '',
    this.starts = false,
    super.key,
  }) : picture = OnceSeen(
         builder: (_, {required seen}) => PagePicture(seen ? pageId : null),
       ),
       width = wide,
       shape = PagePictures.shape;

  /// Tells it from the others the cursor goes between.
  final String id;
  final String title;
  final String note;
  final Widget picture;

  /// What Enter on it does, or a click.
  final VoidCallback onEnter;

  /// Whether the cursor starts on it, put nowhere yet.
  final bool starts;

  /// How wide it would be, where there is room; and how tall what is drawn is
  /// for its width.
  final double width;
  final double shape;

  static const double wide = 204;

  /// Round what is drawn, within the band; and how much wider the whole is.
  static const double _round = 6;
  static const double around = 2 * _round;

  @override
  Widget build(BuildContext context) => CursorSpot(
    id: id,
    starts: starts,
    onEnter: onEnter,
    builder: (context, {required here}) => Semantics(
      button: true,
      selected: here,
      label: note.isEmpty ? title : '$title, $note',
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onEnter,
          canRequestFocus: false,
          hoverColor: here ? context.hereBand : Palette.raised,
          borderRadius: Corners.row,
          child: OnCursorBand(
            there: here,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(_round, _round, _round, 5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AspectRatio(aspectRatio: 1 / shape, child: picture),
                  const SizedBox(height: 6),
                  _Line(title, style: const TextStyle(color: Palette.text)),
                  Builder(
                    builder: (context) => _Line(note, style: context.aside),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.words, {required this.style});

  final String words;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 3),
    child: Text(
      words,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    ),
  );
}

/// What stands in for a picture of something that has none: its icon on a
/// ground of its own.
class FilmSign extends StatelessWidget {
  const FilmSign(this.icon, {super.key});

  final Widget icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Palette.side,
      border: Border.all(color: Palette.line),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Center(child: Transform.scale(scale: 1.8, child: icon)),
  );
}

/// Builds with whether it has come into view, or nearly: what takes long to
/// draw is drawn once it is looked at, and stays.
class OnceSeen extends StatefulWidget {
  const OnceSeen({required this.builder, super.key});

  final Widget Function(BuildContext context, {required bool seen}) builder;

  @override
  State<OnceSeen> createState() => _OnceSeenState();
}

class _OnceSeenState extends State<OnceSeen> {
  /// How far out of view is nearly in it.
  static const double _near = 260;

  ScrollPosition? _position;
  bool _seen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seen) return;
    _position?.removeListener(_look);
    _position = Scrollable.maybeOf(context)?.position?..addListener(_look);
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  void _look() {
    if (!mounted || _seen) return;
    final box = context.findRenderObject();
    final view = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    if (view is RenderBox && view.hasSize) {
      final at = MatrixUtils.transformRect(
        box.getTransformTo(view),
        Offset.zero & box.size,
      );
      if (!(Offset.zero & view.size).inflate(_near).overlaps(at)) return;
    }
    _leave();
    setState(() => _seen = true);
  }

  void _leave() {
    _position?.removeListener(_look);
    _position = null;
  }

  @override
  void dispose() {
    _leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, seen: _seen);
}

/// Cards that belong together, under a name.
typedef FilmPart = ({String title, String? aside, List<FilmCard> cards});

/// Between one card and the next.
const double _apart = 4;

/// Less wide than this, films go on beneath: beside a bar that stands upright.
const double _leastRow = 560;

/// [parts], each in a pane of its own, side by side in one row that goes on past
/// the window; or, beside an upright bar, beneath each other, as many cards to a
/// row as there is room for.
class Film extends StatelessWidget {
  const Film({required this.parts, super.key});

  final List<FilmPart> parts;

  @override
  Widget build(BuildContext context) => PaneStrip(
    panes: <StripPane>[
      for (final part in parts)
        (
          title: part.title,
          aside: part.aside,
          width: _widthOf(part.cards),
          builder: (_, {required narrow}) =>
              narrow ? _FilmRows(part.cards) : _FilmRow(part.cards),
        ),
    ],
  );
}

/// One of several panes in a row: how wide what is in it is, and that, which may
/// have to do with less where they are [narrow] beneath each other.
typedef StripPane = ({
  String title,
  String? aside,
  double width,
  Widget Function(BuildContext context, {required bool narrow}) builder,
});

/// [panes] side by side in one row that goes on past the window, the last as
/// wide as what is left; or, beside an upright bar, beneath each other.
class PaneStrip extends StatelessWidget {
  const PaneStrip({required this.panes, super.key});

  final List<StripPane> panes;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final whole = constraints.maxWidth;
      final narrow = whole < _leastRow;
      final shown = <Widget>[
        for (final pane in panes)
          SpotPane(
            title: pane.title,
            aside: pane.aside,
            child: pane.builder(context, narrow: narrow),
          ),
      ];
      if (narrow) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: paneGap,
          children: shown,
        );
      }
      final widths = <double>[
        for (final pane in panes) pane.width + LayerPane.sides,
      ];
      if (widths.isNotEmpty) {
        final others = widths
            .take(widths.length - 1)
            .fold(0.0, (sum, width) => sum + width + paneGap);
        widths.last = math.max(widths.last, whole - others);
      }
      return _Sideways(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: paneGap,
          children: <Widget>[
            for (final (index, pane) in shown.indexed)
              SizedBox(width: widths[index], child: pane),
          ],
        ),
      );
    },
  );
}

/// [cards] in a pane there is already: in one row that goes on past it, or as
/// many to a row as there is room for.
class FilmStrip extends StatelessWidget {
  const FilmStrip({required this.cards, super.key});

  final List<FilmCard> cards;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < _leastRow
        ? BandGround(child: _FilmRows(cards))
        : _Sideways(child: BandGround(child: _FilmRow(cards))),
  );
}

double _widthOf(List<FilmCard> cards) => math.max(
  FilmCard.wide,
  cards.fold(0.0, (sum, card) => sum + card.width) +
      _apart * math.max(0, cards.length - 1),
);

class _FilmRow extends StatelessWidget {
  const _FilmRow(this.cards);

  final List<FilmCard> cards;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      for (final (index, card) in cards.indexed) ...<Widget>[
        if (index > 0) const SizedBox(width: _apart),
        SizedBox(width: card.width, child: card),
      ],
    ],
  );
}

class _FilmRows extends StatelessWidget {
  const _FilmRows(this.cards);

  final List<FilmCard> cards;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Two to a row at least.
      final most = ((constraints.maxWidth - _apart) / 2).floorToDouble();
      return Wrap(
        spacing: _apart,
        runSpacing: _apart,
        children: <Widget>[
          for (final card in cards)
            SizedBox(width: math.min(card.width, most), child: card),
        ],
      );
    },
  );
}

/// [child] in a row that goes on past what there is to see of it, moved along by
/// the wheel as well as sideways.
class _Sideways extends StatefulWidget {
  const _Sideways({required this.child});

  final Widget child;

  @override
  State<_Sideways> createState() => _SidewaysState();
}

class _SidewaysState extends State<_Sideways> {
  final ScrollController _along = ScrollController();

  @override
  void dispose() {
    _along.dispose();
    super.dispose();
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dx != 0) return;
    final position = _along.position;
    if (position.maxScrollExtent == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      position.jumpTo(
        (position.pixels + event.scrollDelta.dy).clamp(
          0,
          position.maxScrollExtent,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: _wheel,
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        controller: _along,
        scrollDirection: Axis.horizontal,
        // It goes on to the edge of the window, not only of the layer.
        clipBehavior: Clip.none,
        child: widget.child,
      ),
    ),
  );
}

/// The few ways there are to see something in the layer, side by side above it:
/// Tab goes from one to the next.
class LayerTurns extends StatelessWidget {
  const LayerTurns({
    required this.names,
    required this.at,
    required this.onTurn,
    super.key,
  });

  final List<String> names;
  final int at;
  final ValueChanged<int> onTurn;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
    child: Wrap(
      spacing: 4,
      children: <Widget>[
        for (final (index, name) in names.indexed)
          Semantics(
            inMutuallyExclusiveGroup: true,
            selected: index == at,
            child: Material(
              color: index == at ? Palette.picked : Colors.transparent,
              borderRadius: Corners.tab,
              child: InkWell(
                onTap: () => onTurn(index),
                canRequestFocus: false,
                borderRadius: Corners.tab,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  child: Text(
                    name,
                    style: TextStyle(
                      color: index == at ? Palette.text : Palette.quiet,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// What can be done to what the cursor is on, for the pointer: the keys have
/// their own.
class LayerButtons extends StatelessWidget {
  const LayerButtons(this.buttons, {super.key});

  final List<(String, VoidCallback)> buttons;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
    child: Wrap(
      spacing: 4,
      children: <Widget>[
        for (final (label, onPressed) in buttons)
          ExcludeFocus(child: SmallButton(label, onPressed: onPressed)),
      ],
    ),
  );
}

/// A line in a pane there is nothing in.
class NothingHere extends StatelessWidget {
  const NothingHere(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
    child: Text(words, style: Lettering.aside),
  );
}

/// What the views of films have in common: a cursor that h and l take along
/// them in their order, j and k to what is beneath and above, and what follows
/// it.
mixin FilmCursor<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  final FieldCursor cursor = FieldCursor();
  final ViewKeys _pressed = ViewKeys();

  /// Its place in the layer, which hands it the keys.
  ViewPlace get place;

  /// What the cursor goes between, by id, in order.
  List<String> get order;

  /// Which of [order] it starts on.
  String? get start => order.firstOrNull;

  /// What the keys do besides [along].
  KeyLayer get keys;

  /// Called with what the cursor has gone to.
  void looked(String id);

  /// What the cursor is on, or null with nothing there.
  String? get at {
    final put = cursor.putOn;
    return put != null && order.contains(put) ? put : start;
  }

  @override
  void initState() {
    super.initState();
    cursor.addListener(_moved);
  }

  @override
  void dispose() {
    cursor.dispose();
    super.dispose();
  }

  void _moved() {
    if (!mounted) return;
    setState(() {});
    if (at case final id?) looked(id);
  }

  bool _attached = false;

  /// Takes the keys, those pressed as it opened first, now that there is
  /// something for them. To be called as it is built.
  void takeKeys() {
    if (_attached) return;
    _attached = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      cursor.show();
      place.attach(press);
    });
  }

  /// Takes [pressed], saying whether it did.
  bool press(String pressed) =>
      mounted && _pressed.press(context, keys, pressed);

  /// Goes [by] on along them.
  void step(int by) {
    final order = this.order;
    final at = this.at;
    if (at == null) return;
    cursor
      ..put(order[(order.indexOf(at) + by).clamp(0, order.length - 1)])
      ..show();
  }

  void toEnd({required bool last}) {
    if (order.isEmpty) return;
    cursor
      ..put(last ? order.last : order.first)
      ..show();
  }

  /// Leaves what it is on, which is about to go, for what is next to it.
  void leave() {
    final order = this.order;
    final index = at == null ? -1 : order.indexOf(at!);
    if (order.length < 2 || index < 0) return;
    cursor.put(order[index + 1 < order.length ? index + 1 : index - 1]);
  }

  /// The keys that move the cursor.
  List<KeyAction> along(String what) => <KeyAction>[
    KeyAction(
      'l',
      'along $what',
      written: 'h l',
      run: () => step(1),
      also: const <String>[ModeKey.right],
      counted: true,
    ),
    KeyAction(
      'h',
      'back',
      run: () => step(-1),
      also: const <String>[ModeKey.left],
      counted: true,
      listed: false,
    ),
    for (final (key, arrow, way) in const <(String, String, AxisDirection)>[
      ('j', ModeKey.down, AxisDirection.down),
      ('k', ModeKey.up, AxisDirection.up),
    ])
      KeyAction(
        key,
        way.name,
        run: () => cursor.move(way),
        also: <String>[arrow],
        counted: true,
        listed: false,
      ),
    KeyAction(
      '0',
      'The first',
      run: () => toEnd(last: false),
      also: const <String>['^'],
      listed: false,
    ),
    KeyAction.twice('g', 'The first', run: () => toEnd(last: false)).unlisted,
    KeyAction(
      'G',
      'The last',
      run: () => toEnd(last: true),
      also: const <String>[r'$'],
      listed: false,
    ),
  ];

  /// [child] with the cursor among it, in the colour of what it is on: where
  /// one would go is already where one is.
  Widget framed(Widget child, {Color? colour}) => Here(
    colour: colour == null ? context.tones.here : Here.seen(colour),
    child: CursorField(cursor: cursor, child: child),
  );
}
