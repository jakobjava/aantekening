/// How the rows of a notebook's contents are drawn on a phone (ADR 65): as a
/// tree, with a line down beside what lies in something.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';

import '../look/band.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import '../look/tree_row.dart';
import 'library_rows.dart';

/// A row of the contents: its sign or icon, its title, what is said after it,
/// and what is set at the right. For a finger as for a pointer.
class LibraryRowView extends StatelessWidget {
  const LibraryRowView({
    required this.row,
    required this.level,
    required this.onTap,
    this.lineFrom = 0,
    this.onMenu,
    super.key,
  });

  final LibraryRow row;

  /// How deep it lies; and from which level on a line runs down beside what
  /// lies in it.
  final int level;
  final int lineFrom;
  final VoidCallback? onTap;

  /// Shows what can be done to it: a right-click.
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final touched = tones.touched;
    final indent = touched ? Sizes.touchIndent : Sizes.indent;
    final pad = TreeRow.marginOf(context);
    final quiet = TextStyle(
      fontSize: tones.small,
      height: Lettering.smallHeight,
      fontFeatures: Lettering.lining,
      color: tones.muted,
    );
    if (row.kind == LibraryRowKind.heading) {
      return Padding(
        padding: EdgeInsets.fromLTRB(pad + level * indent, 0, pad, 3),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Text(
            row.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: quiet,
          ),
        ),
      );
    }
    final untitled = row.title.isEmpty;
    return Band(
      onTap: onTap,
      onMenu: onMenu,
      child: TreeRow(
        thing: row.thing!,
        colour: switch (row.node) {
          final Notebook notebook => notebookColour(notebook),
          _ => null,
        },
        level: level,
        lineFrom: lineFrom,
        unfolded: row.kind == LibraryRowKind.section ? row.unfolded : null,
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: <Widget>[
              Expanded(
                child: Row(
                  children: <Widget>[
                    Flexible(
                      flex: 3,
                      child: Text(
                        untitled ? 'Untitled' : row.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: tones.body,
                          height: Lettering.bodyHeight,
                          color: untitled ? tones.muted : tones.text,
                          fontWeight: row.kind == LibraryRowKind.notebook
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (row.mark.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          row.mark,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: quiet,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (row.detail.isNotEmpty) ...<Widget>[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.45,
                  ),
                  child: Text(
                    row.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: quiet,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
