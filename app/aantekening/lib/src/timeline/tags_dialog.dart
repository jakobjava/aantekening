/// The tags of a page, given and taken away in a dialog of their own.
library;

import 'dart:async';

import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/chalk.dart';
import '../look/cursor_list.dart';
import '../look/marks.dart';
import '../look/motion.dart';
import '../look/panel.dart';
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
    final tones = context.tones;
    final there = ref.watch(tagsProvider).value ?? const <TagCount>[];
    final offered = _offered(there);
    // However it is closed — Done, Esc, a click beside it — what is typed
    // and not yet added is a tag too.
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (popped) _add(_typed.text);
      },
      child: PanelDialog(
        title: Text('Tags of “${pageTitleOrPlaceholder(widget.title)}”'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Its tags are in boxes of their own heights, scrolled down
              // through where they hold more, and there with nothing in
              // them: the dialog stays the size it opened at, whatever is
              // added or taken away, rather than shrinking and growing
              // about its middle.
              _ChipRow(
                rows: 2,
                controller: _had,
                empty: 'No tags yet',
                children: <Widget>[
                  for (final tag in _tags)
                    TagChip(tag, onRemove: () => _remove(tag)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _typed,
                focusNode: _focus,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: _tags.isEmpty ? 'Add a tag' : 'Add another',
                ),
                onChanged: _changed,
                onSubmitted: _submitted,
              ),
              const SizedBox(height: 10),
              _ChipRow(
                children: <Widget>[
                  for (final tag in offered)
                    TagChip(
                      tag,
                      onPressed: () {
                        _add(tag);
                        _focus.requestFocus();
                      },
                      faint: true,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Enter or a comma adds a tag, Tab the first offered.',
                style: TextStyle(fontSize: Lettering.small, color: tones.faint),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

/// A tag, as "#name": pressed, it does [onPressed]; with [onRemove], it has
/// a cross to take it away. [faint], it is one offered rather than had.
class TagChip extends StatelessWidget {
  const TagChip(
    this.name, {
    this.onPressed,
    this.onRemove,
    this.faint = false,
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
  final bool faint;

  /// Whether it is the one chosen, as the timeline's tag is.
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return Material(
      color: chosen
          ? tones.lift
          : faint
          ? Colors.transparent
          : tones.veil,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: chosen ? tones.emphasis : tones.glassRim),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.zero,
        hoverColor: tones.veil,
        child: Padding(
          padding: EdgeInsets.fromLTRB(9, 3, onRemove == null ? 9 : 3, 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // Cut short where it is longer than there is room for.
              Flexible(
                child: Text(
                  '$prefix$name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Lettering.small,
                    color: chosen
                        ? tones.emphasis
                        : faint
                        ? tones.muted
                        : Chalk.teal,
                  ),
                ),
              ),
              if (count case final count?) ...<Widget>[
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: Lettering.small,
                    color: tones.faint,
                  ),
                ),
              ],
              if (onRemove case final remove?) ...<Widget>[
                const SizedBox(width: 2),
                Tooltip(
                  message: 'Take “$name” away',
                  child: InkWell(
                    onTap: remove,
                    customBorder: const CircleBorder(),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Mark(MarkShape.close, size: 8, color: tones.muted),
                    ),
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

/// Tags, [rows] lines tall whatever they are — scrolled down through
/// where there are more, as a wheel scrolls anything — and saying [empty],
/// if given, where there are none.
class _ChipRow extends StatelessWidget {
  const _ChipRow({
    required this.children,
    this.rows = 1,
    this.controller,
    this.empty,
  });

  final List<Widget> children;
  final int rows;
  final ScrollController? controller;
  final String? empty;

  /// How tall a line of tags is, before larger words make it taller.
  static const double line = 28;

  static const double _spacing = 6;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: rows * CursorList.scaled(context, line) + (rows - 1) * _spacing,
    child: children.isEmpty
        ? Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              height: CursorList.scaled(context, line),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  empty ?? '',
                  style: TextStyle(
                    fontSize: Lettering.small,
                    color: context.tones.faint,
                  ),
                ),
              ),
            ),
          )
        : SingleChildScrollView(
            controller: controller,
            child: Wrap(
              spacing: _spacing,
              runSpacing: _spacing,
              children: <Widget>[
                for (final child in children)
                  SizedBox(
                    height: CursorList.scaled(context, line),
                    child: Align(widthFactor: 1, child: child),
                  ),
              ],
            ),
          ),
  );
}
