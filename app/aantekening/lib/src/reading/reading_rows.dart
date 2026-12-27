/// What the phone's layer is made of: panes with a list in them, and rows a
/// finger is sure to hit (ADR 79).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../files/page_picture.dart';
import '../layer/layer_pane.dart';
import '../look/band.dart';
import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import 'reading_frame.dart';

/// Round the panes, and between one and the next.
const EdgeInsets readingMargin = EdgeInsets.fromLTRB(8, 10, 8, 4);

/// A pane with a list in it, [slivers]: as tall as that is, or as there is room
/// for, the list scrolling under its name.
class ReadingList extends StatelessWidget {
  const ReadingList({
    required this.title,
    required this.slivers,
    this.aside,
    this.sign,
    this.controller,
    this.onDrag = ScrollViewKeyboardDismissBehavior.manual,
    super.key,
  });

  final String title;
  final String? aside;
  final Widget? sign;
  final List<Widget> slivers;
  final ScrollController? controller;
  final ScrollViewKeyboardDismissBehavior onDrag;

  @override
  Widget build(BuildContext context) => LayerPane(
    title: title,
    aside: aside,
    sign: sign,
    shrinks: true,
    child: CustomScrollView(
      controller: controller,
      shrinkWrap: true,
      keyboardDismissBehavior: onDrag,
      slivers: slivers,
    ),
  );
}

/// A small square of [colour], before a notebook's name.
class NotebookSign extends StatelessWidget {
  const NotebookSign(this.colour, {this.size = 12, super.key});

  final Color colour;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: colour, borderRadius: Corners.mark),
  );
}

/// A name over some of the rows of a list.
class ReadingHeading extends StatelessWidget {
  const ReadingHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(9, 12, 9, 4),
    child: Semantics(
      header: true,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: context.tones.small,
          height: Lettering.smallHeight,
          fontWeight: FontWeight.w700,
          color: context.tones.muted,
        ),
      ),
    ),
  );
}

/// What is said while [value] is not there: that it is on its way, or why it is
/// not to come. The layer keeps its height meanwhile.
Widget waitingFor(BuildContext context, Object? error) => error == null
    ? SizedBox(
        height: math.max(160, ReadingFrame.extentOf(context)),
        child: const Loading(),
      )
    : EmptyMessage('The notes could not be listed', detail: '$error');

/// A row to press: a name, with what is said about it beneath or at its right.
class ReadingRow extends StatelessWidget {
  const ReadingRow({
    required this.title,
    required this.onTap,
    this.thing,
    this.pageId,
    this.pictured = false,
    this.inset = 0,
    this.beneath = '',
    this.detail = '',
    this.strip,
    this.quiet = false,
    super.key,
  });

  final String title;

  /// What it is, for its icon; and the page, drawn small in place of that where
  /// the rows are [pictured].
  final Thing? thing;
  final String? pageId;
  final bool pictured;

  /// Null for a row of something that cannot be opened.
  final VoidCallback? onTap;

  /// How far it is set in.
  final double inset;
  final String beneath;
  final String detail;

  /// What there is to see of it, along its foot.
  final Widget? strip;

  /// Whether it says less than the others.
  final bool quiet;

  /// How large a page is drawn in a row, and how tall [strip] is.
  static const Size picture = Size(58, 40);
  static const double stripTall = 42;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final small = TextStyle(
      fontSize: tones.small,
      height: Lettering.smallHeight,
      color: tones.muted,
      fontFeatures: Lettering.lining,
    );
    final second = beneath.isNotEmpty;
    return Band(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: second || pictured ? Sizes.touchTwoLines : Sizes.touch,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(9 + inset, 6, 9, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  if (pictured)
                    _Pictured(pageId: pageId, thing: thing)
                  else if (thing case final thing?)
                    ThingIcon(thing),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: quiet ? tones.small : tones.body,
                            height: Lettering.bodyHeight,
                            color: quiet ? tones.muted : tones.text,
                          ),
                        ),
                        if (second)
                          Text(
                            beneath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: small,
                          ),
                      ],
                    ),
                  ),
                  if (detail.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 130),
                      child: Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small,
                      ),
                    ),
                  ],
                ],
              ),
              if (strip case final strip?)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: SizedBox(
                    height: CursorList.scaled(context, stripTall),
                    child: strip,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A page drawn small, or the icon of anything else where that would be.
class _Pictured extends StatelessWidget {
  const _Pictured({required this.pageId, required this.thing});

  final String? pageId;
  final Thing? thing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 12),
    child: SizedBox.fromSize(
      size: ReadingRow.picture,
      child: pageId != null
          ? PagePicture(pageId)
          : DecoratedBox(
              decoration: BoxDecoration(
                color: Palette.side,
                border: Border.all(color: Palette.line),
                borderRadius: BorderRadius.circular(4),
              ),
              child: thing == null
                  ? null
                  : Center(
                      child: SizedBox(
                        width: Sizes.touchIcon,
                        child: OverflowBox(
                          maxWidth: Sizes.touchIconRoom,
                          alignment: Alignment.centerLeft,
                          child: ThingIcon(thing!),
                        ),
                      ),
                    ),
            ),
    ),
  );
}
