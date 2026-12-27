/// What a tab shows, drawn small: its page, or the sign of what it has in the
/// place of one.
library;

import 'package:flutter/material.dart';

import '../files/page_picture.dart';
import '../look/line_icon.dart';
import '../look/palette.dart';
import 'tab_titles.dart';
import 'tabs.dart';

class TabPicture extends StatelessWidget {
  const TabPicture(this.tab, {super.key});

  final NoteTab tab;

  @override
  Widget build(BuildContext context) {
    final pane = tab.pane;
    if (pane == null) return PagePicture(tab.pageId);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Palette.float,
        border: Border.all(color: Palette.line),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Center(child: LineIconView(paneIcon(pane))),
    );
  }
}
