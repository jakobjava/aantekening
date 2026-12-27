/// How the rows of a notebook's contents are drawn on a phone (ADR 65): as a
/// tree, with a line down beside what lies in something.
library;

import 'package:flutter/material.dart';

import '../look/band.dart';
import '../look/palette.dart';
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
    this.lit = false,
    super.key,
  });

  final LibraryRow row;

  /// How deep it lies; and from which level on a line runs down beside what
  /// lies in it.
  final int level;
  final int lineFrom;
  final VoidCallback? onTap;

  /// Whether it is the page being read.
  final bool lit;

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
      lit: lit,
      child: TreeRow(
        thing: row.thing!,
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
