/// The bar along the foot of the phone: what is being read, which a press opens
/// the layer over, and two keys; or while the layer is open, the way to where
/// one is in it (ADR 79).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/band.dart';
import '../look/line_icon.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../providers.dart';
import '../shell/library_menu.dart' show pageTitleOrPlaceholder;
import 'reading.dart';
import 'reading_rows.dart';

class ReadingBar extends ConsumerWidget {
  const ReadingBar(
    this.at, {
    required this.onAway,
    this.beside = false,
    super.key,
  });

  final ReadingAt at;

  /// Puts the layer away; null where nothing is beneath it, or it stays.
  final VoidCallback? onAway;

  /// Whether the layer stands beside what is read for good.
  final bool beside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = ref.read(readingPlacesProvider.notifier);
    final way = at.way;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      // Larger words than these would not fit beside each other.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Row(
          children: <Widget>[
            Expanded(
              child: AnimatedSwitcher(
                duration: moving(context, Motion.leave),
                child: way == null
                    ? _Reading(key: ValueKey<ReadingPlace?>(at.read), at.read!)
                    : _Way(key: const ValueKey<String>('way'), way),
              ),
            ),
            if (at.read is ReadingPage &&
                (way == null || beside && way is! ReadingContents))
              _BarKey(
                LineIcon.contents,
                label: 'Contents',
                onTap: () => places.go(const ReadingContents()),
              ),
            if (way is! ReadingSearch)
              _BarKey(
                LineIcon.find,
                label: 'Search',
                onTap: () => places.go(const ReadingSearch()),
              ),
            if (way != null && onAway != null)
              _BarKey(LineIcon.down, label: 'Close', onTap: onAway!),
          ],
        ),
      ),
    );
  }
}

const TextStyle _name = TextStyle(
  fontSize: Lettering.touchSmall,
  height: Lettering.smallHeight,
  fontWeight: FontWeight.w600,
  color: Palette.text,
);

/// What is being read: its notebook's colour, and its name.
class _Reading extends ConsumerWidget {
  const _Reading(this.place, {super.key});

  final ReadingPlace place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (sign, name) = switch (place) {
      ReadingPage(:final id, :final notebookId) => (
        NotebookSign(_colourOf(ref, notebookId) ?? Palette.edge),
        pageTitleOrPlaceholder(ref.watch(pageProvider(id)).value?.title ?? ''),
      ),
      _ => (const ThingIcon(Thing.chat), 'Chat'),
    };
    return Semantics(
      label: 'The notes, reading $name',
      excludeSemantics: true,
      button: true,
      onTap: () => _open(ref),
      child: Band(
        key: const ValueKey<String>('Notes'),
        onTap: () => _open(ref),
        child: SizedBox(
          height: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9),
            child: Row(
              children: <Widget>[
                sign,
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _name,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _open(WidgetRef ref) =>
      ref.read(readingPlacesProvider.notifier).go(const ReadingShelf());

  static Color? _colourOf(WidgetRef ref, String? id) {
    final notebook = ref
        .watch(notebooksProvider)
        .value
        ?.where((notebook) => notebook.id == id)
        .firstOrNull;
    return notebook == null ? null : notebookColour(notebook);
  }
}

/// The way to [place] in the layer, its first part leading back there.
class _Way extends ConsumerWidget {
  const _Way(this.place, {super.key});

  final ReadingPlace place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = switch (place) {
      ReadingNotebook(:final id) =>
        ref
                .watch(notebooksProvider)
                .value
                ?.where((notebook) => notebook.id == id)
                .firstOrNull
                ?.title ??
            '',
      ReadingRecent() => 'Recent',
      ReadingLooseChats() => 'Other chats',
      ReadingSearch() => 'Search',
      ReadingContents() => 'On this page',
      _ => null,
    };
    return Row(
      children: <Widget>[
        Semantics(
          button: on != null,
          child: Band(
            onTap: on == null
                ? null
                : () => ref
                      .read(readingPlacesProvider.notifier)
                      .go(const ReadingShelf()),
            child: SizedBox(
              height: 40,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                child: Center(
                  child: Text(
                    'Notes',
                    style: on == null
                        ? _name
                        : _name.copyWith(
                            fontWeight: FontWeight.w400,
                            color: Palette.quiet,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (on != null) ...<Widget>[
          const LineIconView(LineIcon.on, colour: Palette.dim, size: 12),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              on,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _name,
            ),
          ),
        ],
      ],
    );
  }
}

/// A key of the bar, as large as a finger needs.
class _BarKey extends StatelessWidget {
  const _BarKey(this.icon, {required this.label, required this.onTap});

  final LineIcon icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    excludeSemantics: true,
    onTap: onTap,
    child: Band(
      key: ValueKey<String>(label),
      onTap: onTap,
      child: SizedBox.square(
        dimension: Sizes.touch - 2,
        child: Center(child: LineIconView(icon, size: 20)),
      ),
    ),
  );
}
