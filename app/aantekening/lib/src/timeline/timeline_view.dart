/// The tags along the top of the library's recent list (ADR 63, once the
/// timeline of ADR 55): every page, or the pages of one tag, chosen by a
/// click, with how many have each.
library;

import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';

import '../look/cursor_list.dart';
import 'tags_dialog.dart';

/// [tags] in a line, [tag] the one chosen — every page, while it is null.
class TagBar extends StatelessWidget {
  const TagBar({
    required this.tags,
    required this.tag,
    required this.total,
    required this.onTag,
    required this.onTagMenu,
    super.key,
  });

  final List<TagCount> tags;
  final String? tag;

  /// How many pages there are in all.
  final int total;
  final ValueChanged<String?> onTag;
  final ValueChanged<String> onTagMenu;

  /// How tall it is, with words of their usual size.
  static const double height = 40;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: CursorList.scaled(context, height),
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      children: <Widget>[
        _TagButton(
          name: 'All',
          tag: false,
          count: total,
          chosen: tag == null,
          onPressed: () => onTag(null),
        ),
        for (final (:name, :pages) in tags)
          _TagButton(
            name: name,
            count: pages,
            chosen: tag?.toLowerCase() == name.toLowerCase(),
            onPressed: () => onTag(name),
            onMenu: () => onTagMenu(name),
          ),
      ],
    ),
  );
}

/// A tag to show the pages of, with how many there are.
class _TagButton extends StatelessWidget {
  const _TagButton({
    required this.name,
    required this.count,
    required this.chosen,
    required this.onPressed,
    this.tag = true,
    this.onMenu,
  });

  final String name;

  /// Whether it is a tag, rather than every page.
  final bool tag;
  final int count;
  final bool chosen;
  final VoidCallback onPressed;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: GestureDetector(
      onSecondaryTap: onMenu,
      onLongPress: onMenu,
      child: TagChip(
        name,
        prefix: tag ? '#' : '',
        chosen: chosen,
        onPressed: onPressed,
        count: count,
      ),
    ),
  );
}
