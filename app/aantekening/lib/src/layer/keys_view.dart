/// A layer of keys as the layer shows it: its groups as panes side by side,
/// each key a row, a card or a tile, with what there is to see of it.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/band.dart';
import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/here.dart';
import '../look/line_icon.dart';
import '../look/marks.dart';
import '../look/palette.dart';
import '../modes/mode_keys.dart';
import 'field_cursor.dart';
import 'key_tips.dart';
import 'layer.dart';
import 'layer_pane.dart';

/// What [place] shows.
class KeysView extends ConsumerWidget {
  const KeysView(this.place, {super.key});

  final KeysPlace place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layer = place.layer();
    void take(KeyAction action) =>
        ref.read(layerProvider.notifier).take(action);
    return CursorField(
      cursor: place.cursor,
      child: _StartsAt(
        layer.start,
        child: PaneRows(
          panes: <({Widget pane, double share, double least})>[
            for (final groups in _panes(layer))
              (
                pane: SpotPane(
                  title: groups.first.title ?? layer.title,
                  aside: groups.first.aside,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final (index, group) in groups.indexed) ...<Widget>[
                        if (index > 0)
                          const Divider(
                            height: 11,
                            indent: 10,
                            endIndent: 10,
                            color: Palette.line,
                          ),
                        _Group(group: group, tiles: layer.tiles, onTake: take),
                      ],
                    ],
                  ),
                ),
                share: groups.first.share,
                least:
                    (groups.first.cards ? 410 : 290) *
                    math.min(groups.first.share, 1),
              ),
          ],
        ),
      ),
    );
  }
}

/// Says to the keys of a layer which one the cursor starts on.
class _StartsAt extends InheritedWidget {
  const _StartsAt(this.start, {required super.child});

  final String? start;

  static String? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_StartsAt>()?.start;

  @override
  bool updateShouldNotify(_StartsAt old) => start != old.start;
}

/// The groups of [layer] by the pane they are in: each has one of its own, but
/// for those without a name, which go with the one before.
List<List<KeyGroup>> _panes(KeyLayer layer) {
  final panes = <List<KeyGroup>>[];
  for (final group in layer.groups) {
    if (!group.actions.any((action) => action.listed)) continue;
    if (group.title == null && panes.isNotEmpty) {
      panes.last.add(group);
    } else {
      panes.add(<KeyGroup>[group]);
    }
  }
  return panes;
}

class _Group extends StatelessWidget {
  const _Group({
    required this.group,
    required this.tiles,
    required this.onTake,
  });

  final KeyGroup group;
  final bool tiles;
  final ValueChanged<KeyAction> onTake;

  /// How wide a column of rows is, at least.
  static const double _column = 240;

  @override
  Widget build(BuildContext context) {
    final actions = <KeyAction>[
      for (final action in group.actions)
        if (action.listed) action,
    ];
    final Widget body;
    if (tiles) {
      body = Wrap(
        children: <Widget>[
          for (final action in actions)
            _Tile(action: action, onTap: () => onTake(action)),
        ],
      );
    } else if (group.cards) {
      final cards = actions.where((action) => action.field == null).toList();
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final action in actions)
            if (action.field != null)
              _Line(action: action, onTap: () => onTake(action)),
          for (var i = 0; i < cards.length; i += 2) ...<Widget>[
            const SizedBox(height: 5),
            Row(
              children: <Widget>[
                for (var j = i; j < i + 2; j++) ...<Widget>[
                  if (j > i) const SizedBox(width: 5),
                  Expanded(
                    child: j < cards.length
                        ? _Card(action: cards[j], onTap: () => onTake(cards[j]))
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      );
    } else {
      body = _Columns(
        least: _column,
        children: <Widget>[
          for (final action in actions)
            LayerRow(action: action, onTap: () => onTake(action)),
        ],
      );
    }
    return body;
  }
}

/// [children] beside each other in as many columns as fit, each [least] wide or
/// more, read across.
class _Columns extends MultiChildRenderObjectWidget {
  const _Columns({required this.least, required super.children});

  final double least;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderColumns(least);

  @override
  void updateRenderObject(BuildContext context, _RenderColumns object) =>
      object.least = least;
}

class _ColumnsData extends ContainerBoxParentData<RenderBox> {}

class _RenderColumns extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ColumnsData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ColumnsData> {
  _RenderColumns(this._least);

  double _least;
  set least(double least) {
    if (least == _least) return;
    _least = least;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ColumnsData) child.parentData = _ColumnsData();
  }

  // As many whether or not there are children for all of them, for those of the
  // groups in a pane to stand under each other.
  int _across(double width) => math.max(1, (width / _least).floor());

  @override
  void performLayout() {
    final across = _across(constraints.maxWidth);
    final wide = constraints.maxWidth / across;
    var y = 0.0;
    var row = 0.0;
    var i = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(BoxConstraints.tightFor(width: wide), parentUsesSize: true);
      (child.parentData! as _ColumnsData).offset = Offset(i % across * wide, y);
      row = math.max(row, child.size.height);
      if (++i % across == 0) {
        y += row;
        row = 0;
      }
    }
    size = constraints.constrain(Size(constraints.maxWidth, y + row));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

/// What can be pressed in the layer: under the pointer it lights, as the band
/// is there where the keys are.
class LayerKey extends StatelessWidget {
  const LayerKey({
    required this.action,
    required this.onTap,
    required this.builder,
    super.key,
  });

  final KeyAction action;
  final VoidCallback onTap;
  final Widget Function(BuildContext context, {required bool here}) builder;

  @override
  Widget build(BuildContext context) => CursorSpot(
    id: action.key,
    enabled: action.enabled,
    starts: (action.checked ?? false) || action.key == _StartsAt.of(context),
    onEnter: onTap,
    builder: (context, {required here}) => Semantics(
      button: true,
      enabled: action.enabled,
      selected: here,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: action.enabled ? onTap : null,
          canRequestFocus: false,
          hoverColor: here ? context.hereBand : Palette.raised,
          borderRadius: Corners.row,
          child: OnCursorBand(
            there: here,
            child: builder(context, here: here),
          ),
        ),
      ),
    ),
  );
}

/// The icon of [action], or what it gives drawn small, or its key while the
/// keys are named: what it is found by.
List<Widget> _signs(BuildContext context, KeyAction action) => <Widget>[
  if (TipsShown.of(context)) ...<Widget>[
    KeyCap(action.written ?? action.key, enabled: action.enabled),
    const SizedBox(width: 10),
  ],
  if (action.icon case final icon?) ...<Widget>[
    LineIconView(icon, colour: action.enabled ? Palette.text : Palette.dim),
    const SizedBox(width: 10),
  ] else if (action.preview case final preview?) ...<Widget>[
    SizedBox.square(dimension: 18, child: Center(child: preview)),
    const SizedBox(width: 10),
  ],
];

Text _name(KeyAction action) => Text(
  action.label,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(color: action.enabled ? Palette.text : Palette.dim),
);

/// One key in a list: its icon, what it does, and at its end what there is to
/// see of it, or whether it is on.
class LayerRow extends StatelessWidget {
  const LayerRow({required this.action, required this.onTap, super.key});

  final KeyAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LayerKey(
    action: action,
    onTap: onTap,
    builder: (context, {required here}) => SizedBox(
      height: CursorList.scaled(context, Sizes.panelRow),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: CustomMultiChildLayout(
          delegate: _NameFirst(),
          children: <Widget>[
            LayoutId(
              id: _RowPart.signs,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: _signs(context, action),
              ),
            ),
            LayoutId(id: _RowPart.name, child: _name(action)),
            if (action.detail case final detail?)
              LayoutId(
                id: _RowPart.detail,
                child: ExcludeSemantics(
                  child: FittedBox(fit: BoxFit.scaleDown, child: detail),
                ),
              ),
            if (action.note case final note?)
              LayoutId(
                id: _RowPart.note,
                child: ExcludeSemantics(child: note),
              ),
            if (action.checked ?? false)
              LayoutId(
                id: _RowPart.check,
                child: const Mark(
                  MarkShape.check,
                  size: 11,
                  color: Palette.text,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

enum _RowPart { signs, name, detail, note, check }

/// Sets out a row of the menu: what it is found by and its name from the left,
/// the rest from the right in the room the whole of the name leaves.
class _NameFirst extends MultiChildLayoutDelegate {
  _NameFirst();

  /// Between what stands in the row.
  static const double _gap = 8;

  /// What is left with less room than this says nothing any more.
  static const double _least = 24;

  @override
  void performLayout(Size size) {
    Size laid(_RowPart part, double room) => layoutChild(
      part,
      BoxConstraints.loose(Size(math.max(0, room), size.height)),
    );
    void put(_RowPart part, Size of, double x) =>
        positionChild(part, Offset(x, (size.height - of.height) / 2));

    final signs = laid(_RowPart.signs, size.width);
    put(_RowPart.signs, signs, 0);
    var end = size.width;
    if (hasChild(_RowPart.check)) {
      final check = laid(_RowPart.check, end - signs.width);
      end -= check.width;
      put(_RowPart.check, check, end);
      end -= _gap;
    }
    final name = laid(_RowPart.name, end - signs.width);
    put(_RowPart.name, name, signs.width);
    final from = signs.width + name.width + _gap;
    for (final part in <_RowPart>[_RowPart.note, _RowPart.detail]) {
      if (!hasChild(part)) continue;
      final room = end - from;
      final seen = laid(part, room < _least ? 0 : room);
      put(part, seen, end - seen.width);
      end -= seen.width + _gap;
    }
  }

  @override
  bool shouldRelayout(_NameFirst oldDelegate) => false;
}

/// One key as a card: its name, and beneath it what there is to see of it.
class _Card extends StatelessWidget {
  const _Card({required this.action, required this.onTap});

  final KeyAction action;
  final VoidCallback onTap;

  /// How tall what there is to see of it is.
  static const double _seen = 44;

  @override
  Widget build(BuildContext context) => LayerKey(
    action: action,
    onTap: onTap,
    builder: (context, {required here}) => Container(
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
      decoration: BoxDecoration(
        border: Border.all(color: here ? Colors.transparent : Palette.line),
        borderRadius: Corners.row,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              ..._signs(context, action),
              Expanded(child: _name(action)),
              if (action.note case final note?) ExcludeSemantics(child: note),
            ],
          ),
          const SizedBox(height: 7),
          SizedBox(
            height: _seen,
            child: ExcludeSemantics(child: action.detail),
          ),
        ],
      ),
    ),
  );
}

/// One key as a line to type into, which it opens.
class _Line extends StatelessWidget {
  const _Line({required this.action, required this.onTap});

  final KeyAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LayerKey(
    action: action,
    onTap: onTap,
    builder: (context, {required here}) => Container(
      height: CursorList.scaled(context, 38),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: here ? null : Palette.side,
        border: Border.all(color: here ? Colors.transparent : Palette.line),
        borderRadius: Corners.row,
      ),
      child: Row(
        children: <Widget>[
          ..._signs(context, action),
          Expanded(
            child: Text(
              action.field!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: here ? Palette.text : Palette.dim),
            ),
          ),
        ],
      ),
    ),
  );
}

/// One key in a gallery: what it gives, drawn, its key in a corner while the
/// keys are named.
class _Tile extends StatelessWidget {
  const _Tile({required this.action, required this.onTap});

  final KeyAction action;
  final VoidCallback onTap;

  static const double _width = 54;
  static const double _height = 46;

  @override
  Widget build(BuildContext context) {
    final checked = action.checked ?? false;
    return withTooltip(
      action.label,
      LayerKey(
        action: action,
        onTap: onTap,
        builder: (context, {required here}) => Container(
          width: _width,
          height: _height,
          decoration: BoxDecoration(
            border: Border.all(
              color: checked ? Palette.quiet : Colors.transparent,
            ),
            borderRadius: Corners.row,
          ),
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Center(child: action.preview ?? Text(action.label)),
                ),
              ),
              if (TipsShown.of(context))
                Positioned(
                  left: 4,
                  top: 3,
                  child: Text(
                    action.key,
                    style: Lettering.label(color: Palette.blueWords)
                        .copyWith(height: 1),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
