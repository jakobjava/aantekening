/// The tags in a line over the pages written on lately, to see those of one of
/// them; and what can be done to a tag wherever it is.
library;

import 'dart:async';

import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/motion.dart';
import '../look/palette.dart';
import '../look/panel_dialog.dart';
import '../modes/mode_keys.dart';
import '../reported.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import 'tags_dialog.dart';
import 'timeline.dart';

/// [tags] in a line, [tag] the one chosen — every page, while it is null — kept
/// in view.
class TagStrip extends StatefulWidget {
  const TagStrip({
    required this.tags,
    required this.tag,
    required this.onTag,
    required this.onMenu,
    super.key,
  });

  final List<TagCount> tags;
  final String? tag;
  final ValueChanged<String?> onTag;

  /// Asked what can be done to a tag, by a right-click.
  final ValueChanged<String> onMenu;

  @override
  State<TagStrip> createState() => _TagStripState();
}

class _TagStripState extends State<TagStrip> {
  final GlobalKey _chosen = GlobalKey();

  @override
  void didUpdateWidget(TagStrip old) {
    super.didUpdateWidget(old);
    if (old.tag == widget.tag) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chosen.currentContext case final chip? when chip.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            chip,
            alignment: 0.5,
            duration: moving(chip, Motion.glide),
            curve: Motion.ease,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget chip(String name, {String? tag, int? count}) => KeyedSubtree(
      key: tag == widget.tag ? _chosen : null,
      child: GestureDetector(
        onSecondaryTap: tag == null ? null : () => widget.onMenu(tag),
        child: ExcludeFocus(
          child: TagChip(
            name,
            prefix: tag == null ? '' : '#',
            count: count,
            chosen: tag == widget.tag,
            onPressed: () => widget.onTag(tag),
          ),
        ),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 3,
        children: <Widget>[
          chip('All'),
          for (final (:name, :pages) in widget.tags)
            chip(name, tag: name, count: pages),
        ],
      ),
    );
  }
}

/// What a right-click on [tag] offers; [onTag] is told what it is called by then,
/// or null once it is gone.
KeyLayer tagKeys(
  BuildContext context,
  WidgetRef ref,
  String tag, {
  required ValueChanged<String?> onTag,
}) => KeyLayer.of('#$tag', <KeyAction>[
  KeyAction(
    'R',
    'Rename the tag …',
    run: () => unawaited(renameTag(context, ref, tag, onTag)),
  ),
  KeyAction(
    'X',
    'Take the tag off every page …',
    run: () => unawaited(removeTag(context, ref, tag, onTag)),
  ),
]);

/// Asks what to call [tag] on every page that has it: the name of another joins
/// it to that.
Future<void> renameTag(
  BuildContext context,
  WidgetRef ref,
  String tag,
  ValueChanged<String?> onTag,
) => runReported(context, 'The tag could not be renamed', () async {
  final name = await promptForName(
    context,
    title: 'Rename #$tag',
    hint: tag,
    initial: tag,
    action: 'Rename',
  );
  if (name == null) return;
  await ref.read(libraryActionsProvider).renameTag(tag, name);
  if (TagRepository.normalize(name) case final renamed?) onTag(renamed);
});

/// Takes [tag] off every page, once that is said again.
Future<void> removeTag(
  BuildContext context,
  WidgetRef ref,
  String tag,
  ValueChanged<String?> onTag,
) => runReported(context, 'The tag could not be taken off', () async {
  final pages = (ref.read(tagsProvider).value ?? const <TagCount>[])
      .where((each) => each.name == tag)
      .firstOrNull
      ?.pages;
  final have = switch (pages) {
    1 => 'One page has it. ',
    final count? => '$count pages have it. ',
    null => '',
  };
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (context) => PanelDialog(
      title: 'Take #$tag off every page?',
      content: Text('${have}The pages stay as they are, without the tag.'),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Take it off'),
        ),
      ],
    ),
  );
  if (sure != true) return;
  await ref.read(libraryActionsProvider).removeTag(tag);
  onTag(null);
});
