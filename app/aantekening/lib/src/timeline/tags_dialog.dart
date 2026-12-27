/// The tags of a page, given and taken away in a dialog of their own.
library;

import 'dart:async';

import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/fields.dart';
import '../look/marks.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/panel_dialog.dart';
import '../look/tones.dart';
import '../reported.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import 'timeline.dart';

/// Shows the tags of page [pageId], called [title], to add to and take
/// from. Each change is kept as it is made.
Future<void> editPageTags(
  BuildContext context,
  WidgetRef ref, {
  required String pageId,
  required String title,
}) async {
  final tags = await ref.read(pageTagsProvider(pageId).future);
  if (!context.mounted) return;
  await showAppDialog<void>(
    context: context,
    builder: (context) =>
        TagsDialog(pageId: pageId, title: title, initial: tags),
  );
}

/// The dialog behind [editPageTags]: the page's tags, each with a cross to
/// take it away, and a line to type another in, offering the tags there
/// are as it is typed.
///
/// Enter adds what is typed — or, with nothing typed, closes the dialog —
/// a comma does too, Tab takes the first tag offered, and Backspace on an
/// empty line takes the last tag away. What is typed when it closes is
/// added as well.
class TagsDialog extends ConsumerStatefulWidget {
  const TagsDialog({
    required this.pageId,
    required this.title,
    required this.initial,
    super.key,
  });

  final String pageId;
  final String title;
  final List<String> initial;

  /// How many of the tags there are are offered at once.
  static const int offered = 8;

  @override
  ConsumerState<TagsDialog> createState() => _TagsDialogState();
}

class _TagsDialogState extends ConsumerState<TagsDialog> {
  late final List<String> _tags = List<String>.of(widget.initial);
  final TextEditingController _typed = TextEditingController();

  /// Scrolls the page's tags, to the one added last.
  final ScrollController _had = ScrollController();
  late final FocusNode _focus = FocusNode(onKeyEvent: _key);

  /// The changes being kept, one after another, so the last one made is
  /// the one kept last.
  Future<void> _keeping = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _typed.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _typed.dispose();
    _focus.dispose();
    _had.dispose();
    super.dispose();
  }

  bool _has(String tag) =>
      _tags.any((each) => each.toLowerCase() == tag.toLowerCase());

  /// The tags there are that the page has not, beginning with or holding
  /// what is typed, those beginning with it first.
  List<String> _offered(List<TagCount> there) {
    final typed = (TagRepository.normalize(_typed.text) ?? '').toLowerCase();
    final free = <String>[
      for (final (:name, pages: _) in there)
        if (!_has(name) && name.toLowerCase().contains(typed)) name,
    ];
    final starting = <String>[
      for (final name in free)
        if (name.toLowerCase().startsWith(typed)) name,
    ];
    return <String>[
      ...starting,
      ...free.where((name) => !starting.contains(name)),
    ].take(TagsDialog.offered).toList();
  }

  void _keep() {
    final tags = List<String>.of(_tags);
    final actions = ref.read(libraryActionsProvider);
    final before = _keeping;
    _keeping = runReported(context, 'The tags could not be kept', () async {
      await before;
      await actions.setTags(widget.pageId, tags);
    });
  }

  /// Adds [typed] as a tag, spelled as a tag there is already, if there is
  /// one so spelled but for case.
  void _add(String typed) {
    final name = TagRepository.normalize(typed);
    _typed.clear();
    if (name == null || _has(name)) return;
    final there = ref.read(tagsProvider).value ?? const <TagCount>[];
    final same = there
        .where((tag) => tag.name.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    setState(() => _tags.add(same?.name ?? name));
    _keep();
    // The tag added shows, at the end of its row.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_had.hasClients) _had.jumpTo(_had.position.maxScrollExtent);
    });
  }

  void _remove(String tag) {
    setState(() => _tags.remove(tag));
    _keep();
    _focus.requestFocus();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace &&
        _typed.text.isEmpty &&
        _tags.isNotEmpty) {
      _remove(_tags.last);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab && event is KeyDownEvent) {
      final first = _offered(ref.read(tagsProvider).value ?? const <TagCount>[])
          .firstOrNull;
      if (first == null) return KeyEventResult.ignored;
      _add(first);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _submitted(String typed) {
    if (TagRepository.normalize(typed) == null) {
      Navigator.of(context).maybePop();
      return;
    }
    _add(typed);
    _focus.requestFocus();
  }

  void _changed(String typed) {
    // A comma ends a tag, as Enter does.
    if (!typed.contains(',')) return;
    final parts = typed.split(',');
    for (final part in parts.take(parts.length - 1)) {
      _add(part);
    }
    _typed.text = parts.last;
  }

  @override
  Widget build(BuildContext context) {
    final there = ref.watch(tagsProvider).value ?? const <TagCount>[];
    final offered = _offered(there);
    void close() => Navigator.of(context).maybePop();
    // However it is closed — the cross, Esc, a press beside it — what is
    // typed and not yet added is a tag too.
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (popped) _add(_typed.text);
      },
      child: PanelDialog(
        title: 'Tags',
        about: pageTitleOrPlaceholder(widget.title),
        onClose: close,
        fromTop: true,
        line: TypeLine(
          label: _tags.isEmpty ? 'Tag this page' : 'Another tag',
          bare: true,
          padding: Sizes.panelPadding,
          controller: _typed,
          focusNode: _focus,
          autofocus: true,
          onChanged: _changed,
          onSubmitted: _submitted,
        ),
        // Its tags and those offered are each in a place that is there with
        // nothing in it, and scrolled down through where they hold more: the
        // dialog holds still, whatever is added or taken away.
        padding: const EdgeInsets.symmetric(
          horizontal: Sizes.panelPadding,
          vertical: 12,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _ChipRow(
              controller: _had,
              empty: 'No tags yet',
              children: <Widget>[
                for (final tag in _tags)
                  TagChip(tag, onRemove: () => _remove(tag)),
              ],
            ),
            // Those of other pages, once there are any but its own.
            if (there.any((tag) => !_tags.contains(tag.name))) ...<Widget>[
              const SizedBox(height: 12),
              const Text('On other pages', style: Lettering.aside),
              const SizedBox(height: 4),
              _ChipRow(
                empty: 'None like that',
                // Their words, without a ground, begin where the rest do.
                outwards: 8,
                children: <Widget>[
                  for (final tag in offered)
                    TagChip(
                      tag,
                      onPressed: () {
                        _add(tag);
                        _focus.requestFocus();
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
        keys: <String>[
          'Enter  add it',
          if (offered.isNotEmpty) 'Tab  the first offered',
          'Esc  close',
        ],
      ),
    );
  }
}

/// A tag, as "#name": pressed, it does [onPressed]; with [onRemove], it is
/// one something has, with a cross to take it away.
class TagChip extends StatelessWidget {
  const TagChip(
    this.name, {
    this.onPressed,
    this.onRemove,
    this.chosen = false,
    this.prefix = '#',
    this.count,
    super.key,
  });

  final String name;

  /// Put before [name]: a tag's `#`.
  final String prefix;

  /// How many pages have it, shown after it, if given.
  final int? count;
  final VoidCallback? onPressed;
  final VoidCallback? onRemove;

  /// Whether it is the one chosen, as the timeline's tag is.
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return Material(
      // The one chosen, and those a page has, on a raised band; those
      // offered without.
      color: chosen || onRemove != null ? tones.lift : Colors.transparent,
      borderRadius: Corners.tab,
      child: InkWell(
        onTap: onPressed,
        borderRadius: Corners.tab,
        hoverColor: tones.veil,
        child: Container(
          constraints: BoxConstraints(
            minHeight: tones.touched ? Sizes.touch : TabWords.height,
          ),
          padding: EdgeInsets.only(left: 8, right: onRemove == null ? 8 : 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // Cut short where it is longer than there is room for.
              Flexible(
                child: Text(
                  '$prefix$name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Lettering.label(color: Palette.blueWords),
                ),
              ),
              if (count case final count?) ...<Widget>[
                const SizedBox(width: 5),
                Text('$count', style: Lettering.aside),
              ],
              if (onRemove case final remove?) ...<Widget>[
                MarkButton(
                  MarkShape.close,
                  tooltip: 'Take “$name” away',
                  size: TabWords.height,
                  markSize: 9,
                  onPressed: remove,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Tags beside each other, in as many lines as they need, up to [_most], and
/// scrolled down through where they need more; a line where there are none,
/// saying so.
class _ChipRow extends StatelessWidget {
  const _ChipRow({
    required this.children,
    required this.empty,
    this.controller,
    this.outwards = 0,
  });

  final List<Widget> children;
  final String empty;
  final ScrollController? controller;

  /// How far past its left side the tags begin.
  final double outwards;

  /// How tall a line of tags is, before larger words make it taller.
  static const double line = TabWords.height;

  static const double _spacing = 6;
  static const int _most = 4;

  @override
  Widget build(BuildContext context) {
    final line = CursorList.scaled(context, _ChipRow.line);
    return AnimatedSize(
      duration: moving(context, Motion.fold),
      curve: Motion.ease,
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: line,
          maxHeight: _most * line + (_most - 1) * _spacing,
        ),
        child: children.isEmpty
            ? SizedBox(
                height: line,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(empty, style: Lettering.aside),
                ),
              )
            : Transform.translate(
                offset: Offset(-outwards, 0),
                child: SingleChildScrollView(
                  controller: controller,
                  child: Wrap(
                    spacing: _spacing,
                    runSpacing: _spacing,
                    children: <Widget>[
                      for (final child in children)
                        SizedBox(
                          height: line,
                          child: Align(widthFactor: 1, child: child),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
