/// What there is to see of each thing in the menu without opening it: the pages
/// written on last, the pen in hand, the tags of the page.
library;

import 'dart:math' as math;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_math/aantekening_math.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/palette.dart';
import '../editor/text/text_box_controller.dart';
import '../editor/text/text_styles.dart';
import '../files/bin_view.dart' show binProvider;
import '../files/page_picture.dart';
import '../look/band.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../providers.dart';
import '../shell/library_menu.dart' show pageTitleOrPlaceholder;
import '../shell/recent_pages.dart';
import '../shell/tabs.dart';
import '../timeline/timeline.dart';

/// The pages opened lately but for the one open, the latest first.
final pagesBeforeProvider = Provider<List<String>>((ref) {
  final open = ref.watch(selectedPageProvider);
  return <String>[
    for (final id in ref.watch(recentPagesProvider))
      if (id != open) id,
  ];
});

/// The notebook and the section one is in, as a line down from one to the
/// other.
class WhereSight extends ConsumerWidget {
  const WhereSight({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notebookId = ref.watch(selectedNotebookProvider);
    final sectionId = ref.watch(selectedSectionProvider);
    final notebook = ref
        .watch(notebooksProvider)
        .value
        ?.where((notebook) => notebook.id == notebookId)
        .firstOrNull;
    if (notebook == null) return const SizedBox.shrink();
    final section = sectionId == null
        ? null
        : ref.watch(sectionProvider(sectionId)).value;
    Widget line(Widget sign, String name, Color colour) => Expanded(
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 18,
            child: Align(alignment: Alignment.centerLeft, child: sign),
          ),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Lettering.label(color: colour),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        line(
          Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: notebookColour(notebook),
              borderRadius: Corners.mark,
            ),
          ),
          notebook.title,
          context.aside.color!,
        ),
        if (section != null)
          line(
            Container(
              width: 1,
              margin: const EdgeInsets.only(left: 5),
              color: Palette.edge,
            ),
            section.title,
            Palette.text,
          )
        else
          const Spacer(),
      ],
    );
  }
}

/// Up to three pages side by side, drawn small.
class PagesSight extends StatelessWidget {
  const PagesSight(this.pages, {super.key});

  /// Each by its id, null for one with nothing on it.
  final List<String?> pages;

  static const int _most = 3;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      for (var i = 0; i < _most; i++) ...<Widget>[
        if (i > 0) const SizedBox(width: 5),
        Expanded(
          child: i < pages.length
              ? PagePicture(pages[i])
              : const SizedBox.shrink(),
        ),
      ],
    ],
  );
}

/// One page drawn small, its name beside it.
class PageSight extends ConsumerWidget {
  const PageSight(this.pageId, {super.key});

  final String pageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    children: <Widget>[
      AspectRatio(
        aspectRatio: 1 / PagePictures.shape * 1.24,
        child: PagePicture(pageId),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Text(
          pageTitleOrPlaceholder(
            ref.watch(pageProvider(pageId)).value?.title ?? '',
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.aside,
        ),
      ),
    ],
  );
}

/// The pages written on last.
class RecentSight extends ConsumerWidget {
  const RecentSight({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PagesSight(<String>[
    for (final entry in ref.watch(latelyProvider).take(3)) entry.page.id,
  ]);
}

/// The tabs, from the one showing on.
class TabsSight extends ConsumerWidget {
  const TabsSight({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = ref.watch(tabsProvider);
    final from = math.max(0, math.min(tabs.active, tabs.tabs.length - 3));
    return PagesSight(<String?>[
      for (final tab in tabs.tabs.skip(from).take(3)) tab.pageId,
    ]);
  }
}

/// A word on something, said quietly.
class Said extends StatelessWidget {
  const Said(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) => Text(
    words,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: context.aside,
  );
}

/// A small ground to say something on.
class SightChip extends StatelessWidget {
  const SightChip(this.child, {super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(
      color: Palette.text.withValues(alpha: 0.12),
      borderRadius: Corners.tab,
    ),
    child: child,
  );
}

/// What the text being written is set in, in itself, and how large.
class TextSight extends StatelessWidget {
  const TextSight(this.state, {super.key});

  final TextFormatState state;

  @override
  Widget build(BuildContext context) {
    final font = state.font;
    final points = state.fontSize;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SightChip(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Text(
              font ?? 'Sans',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.aside.copyWith(
                fontFamily: font,
                fontFamilyFallback: font == null
                    ? null
                    : RichTextStyles.typefacesFor(font),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${points.toStringAsFixed(points % 1 == 0 ? 0 : 1)} pt',
          style: context.aside,
        ),
      ],
    );
  }
}

/// A line of the ink in hand, on paper.
class InkSight extends StatelessWidget {
  const InkSight(this.pen, {super.key});

  final PenSettings pen;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: CustomPaint(size: const Size(74, 20), painter: _InkWave(pen)),
      ),
      const SizedBox(width: 6),
      Text(
        '${pen.width.toStringAsFixed(pen.width % 1 == 0 ? 0 : 1)} pt',
        style: context.aside,
      ),
    ],
  );
}

class _InkWave extends CustomPainter {
  const _InkWave(this.pen);

  final PenSettings pen;

  @override
  void paint(Canvas canvas, Size size) {
    final inverse = pen.color == NoteColors.inverse;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = inverse ? PaperPalette.ink : PaperPalette.paper,
    );
    final path = Path();
    for (var x = 8.0; x <= size.width - 8; x++) {
      final y =
          size.height / 2 -
          math.sin((x - 8) / (size.width - 16) * 4 * math.pi) * 4;
      x == 8 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = inverse
            ? PaperPalette.paper
            : Color(NotePalette.opaque(pen.color))
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = pen.width.clamp(1, 9),
    );
  }

  @override
  bool shouldRepaint(_InkWave old) => old.pen != pen;
}

/// A few signs of formulas, set as they are.
class FormulasSight extends StatelessWidget {
  const FormulasSight({super.key});

  @override
  Widget build(BuildContext context) => MathView(
    source: r'\Sigma\ \sqrt{\ }\ \int',
    mode: MathMode.latex,
    displayStyle: false,
    textStyle: TextStyle(fontSize: 12, color: context.aside.color),
  );
}

/// The tags of the page open.
class TagsSight extends ConsumerWidget {
  const TagsSight(this.pageId, {super.key});

  final String pageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags = ref.watch(pageTagsProvider(pageId)).value ?? const <String>[];
    final more = tags.length - 2;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final tag in tags.take(2)) ...<Widget>[
          Flexible(
            child: SightChip(
              Text(
                '#$tag',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Lettering.label(color: Palette.blueWords),
              ),
            ),
          ),
          const SizedBox(width: 5),
        ],
        if (more > 0) Text('+$more', style: context.aside),
      ],
    );
  }
}

/// The paper of the page, and how large it is seen.
class ViewSight extends StatelessWidget {
  const ViewSight({required this.paper, required this.zoom, super.key});

  final int paper;
  final double zoom;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Container(
        width: 30,
        height: 20,
        decoration: BoxDecoration(
          color: Color(paper | 0xFF000000),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 6),
      Text('${(zoom * 100).round()} %', style: context.aside),
    ],
  );
}

/// The section what is made now is made in.
class SectionSight extends ConsumerWidget {
  const SectionSight({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(selectedSectionProvider);
    final section = id == null ? null : ref.watch(sectionProvider(id)).value;
    return Said(section?.title ?? '');
  }
}

/// How many things are in the bin.
class BinSight extends ConsumerWidget {
  const BinSight({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(binProvider).value?.length ?? 0;
    return Said(count == 0 ? 'empty' : '$count');
  }
}

/// How many pages there are.
class PageCountSight extends ConsumerWidget {
  const PageCountSight({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(pageCountsProvider).value;
    final pages = counts?.values.fold(0, (sum, count) => sum + count);
    return Said(pages == null ? '' : '$pages');
  }
}
