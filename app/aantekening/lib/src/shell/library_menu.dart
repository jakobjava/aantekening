/// The right-click menus of the navigation panes, and the dialogs they open.
library;

import 'dart:async';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../command_menu.dart';
import '../files/export_flow.dart';
import '../files/pdf_export.dart';
import '../files/section_files.dart';
import '../look/glass.dart';
import '../look/icons.dart';
import '../look/motion.dart';
import '../reported.dart';
import '../timeline/tags_dialog.dart';
import 'library_actions.dart';
import 'new_page_dialog.dart';

/// The name shown for [node], which for a page without a title is a
/// stand-in.
String displayTitle(TreeNode node) =>
    node is PageRef ? pageTitleOrPlaceholder(node.title) : node.title;

/// A page's title, or a stand-in for a page without one.
String pageTitleOrPlaceholder(String title) =>
    title.trim().isEmpty ? 'Untitled' : title;

/// Shows what can be done to a notebook, section or page.
///
/// The commands come in the same order whatever [node] is: opening it —
/// a page in a tab of its own — and copying a link to it first,
/// then making something new, then cutting, copying and pasting, then
/// renaming and deleting.
Future<void> showLibraryMenu(
  BuildContext context,
  WidgetRef ref,
  TreeNode node,
) {
  if (node is FileRef) return showFileMenu(context, ref, node);
  final actions = ref.read(libraryActionsProvider);
  final clip = ref.read(libraryClipboardProvider);

  Future<void> rename() =>
      renameNamed(context, ref, node, asking: 'Rename the ${_kindOf(node)}');

  Future<void> delete() => deleteToBin(context, ref, node);

  final create = switch (node) {
    Notebook(:final id) => <MenuCommand>[
      MenuCommand(
        'New section',
        () => createNamedSection(context, ref, notebookId: id),
        icon: AppIcon.folder,
      ),
    ],
    Section(:final id, :final notebookId) => <MenuCommand>[
      MenuCommand(
        'New page',
        () => createChosenPage(context, ref, sectionId: id),
        icon: AppIcon.page,
      ),
      MenuCommand(
        'Add files…',
        () => unawaited(chooseFilesFor(context, ref, id)),
        icon: AppIcon.folder,
      ),
      MenuCommand(
        'New subsection',
        () => createNamedSection(
          context,
          ref,
          notebookId: notebookId,
          parentId: id,
        ),
        icon: AppIcon.folder,
      ),
    ],
    PageRef(:final id, :final sectionId) => <MenuCommand>[
      MenuCommand(
        'New page',
        () => createChosenPage(context, ref, sectionId: sectionId),
        icon: AppIcon.page,
      ),
      MenuCommand(
        'New subpage',
        () =>
            createChosenPage(context, ref, sectionId: sectionId, parentId: id),
        icon: AppIcon.page,
      ),
    ],
    _ => const <MenuCommand>[],
  };

  final pasteLabel = switch (clip?.node) {
    PageRef() => 'Paste page',
    Section() => 'Paste section',
    FileRef() => 'Paste file',
    _ => 'Paste',
  };
  final paste = MenuCommand(
    pasteLabel,
    actions.canPaste(node) ? pasteOnto(context, ref, node) : null,
    icon: AppIcon.paste,
  );

  final link = switch (node) {
    Notebook(:final id) => NoteLink.notebook(id),
    Section(:final id) => NoteLink.section(id),
    _ => NoteLink.page(node.id),
  };

  return showCommandMenu(context, <List<MenuCommand>>[
    <MenuCommand>[
      if (node is PageRef)
        MenuCommand(
          'Open in new tab',
          reportedly(
            context,
            'The page could not be opened',
            () => actions.openInNewTab(node),
          ),
          icon: AppIcon.newTab,
        ),
      MenuCommand(
        'Copy link',
        () => unawaited(Clipboard.setData(ClipboardData(text: '$link'))),
        icon: AppIcon.link,
      ),
    ],
    create,
    <MenuCommand>[
      // A notebook is not moved or copied on its own; sections are pasted
      // into it.
      if (node is! Notebook) ...<MenuCommand>[
        MenuCommand('Cut', () => actions.cut(node), icon: AppIcon.cut),
        MenuCommand('Copy', () => actions.copy(node), icon: AppIcon.copy),
      ],
      paste,
    ],
    <MenuCommand>[
      MenuCommand(
        'Export…',
        () => unawaited(exportNotes(context, ref, node)),
        icon: AppIcon.export,
      ),
      MenuCommand(
        'Save as PDF…',
        () => unawaited(exportPdf(context, node)),
        icon: AppIcon.export,
      ),
    ],
    <MenuCommand>[
      if (node is PageRef)
        MenuCommand(
          'Tags…',
          () => unawaited(
            editPageTags(context, ref, pageId: node.id, title: node.title),
          ),
        ),
      MenuCommand('Rename', rename, icon: AppIcon.rename),
      MenuCommand('Delete', delete, icon: AppIcon.bin),
    ],
  ]);
}

/// Asks for a new name for [node], [asking] so, and renames it.
Future<void> renameNamed(
  BuildContext context,
  WidgetRef ref,
  TreeNode node, {
  required String asking,
}) =>
    runReported(context, 'The ${_kindOf(node)} could not be renamed', () async {
      final title = await promptForName(
        context,
        title: asking,
        hint: displayTitle(node),
        initial: node.title,
        action: 'Rename',
      );
      if (title != null) {
        await ref.read(libraryActionsProvider).rename(node, title);
      }
    });

/// Asks for a name and creates a notebook with it.
Future<void> createNamedNotebook(BuildContext context, WidgetRef ref) =>
    runReported(context, 'The notebook could not be made', () async {
      final title = await promptForName(
        context,
        title: 'New notebook',
        hint: 'Notebook',
      );
      if (title != null) {
        await ref.read(libraryActionsProvider).createNotebook(title);
      }
    });

/// Asks for a name and creates a section with it in [notebookId], as a
/// subsection of [parentId] when given.
Future<void> createNamedSection(
  BuildContext context,
  WidgetRef ref, {
  required String notebookId,
  String? parentId,
}) => runReported(context, 'The section could not be made', () async {
  final title = await promptForName(
    context,
    title: parentId == null ? 'New section' : 'New subsection',
    hint: 'Section',
  );
  if (title == null) return;
  await ref
      .read(libraryActionsProvider)
      .createSection(notebookId: notebookId, title: title, parentId: parentId);
});

/// Pastes what is cut or copied onto [node], as a command, saying so if it
/// cannot be.
VoidCallback pasteOnto(BuildContext context, WidgetRef ref, TreeNode node) {
  final actions = ref.read(libraryActionsProvider);
  final pasted = switch (ref.read(libraryClipboardProvider)?.node) {
    PageRef() => 'page',
    _ => 'section',
  };
  return reportedly(
    context,
    'The $pasted could not be pasted',
    () => actions.paste(node),
  );
}

/// Puts [moved] above or below [beside], as [LibraryActions.arrange] does,
/// saying so if it cannot be.
void arrangeReported(
  BuildContext context,
  WidgetRef ref,
  TreeNode moved,
  TreeNode beside, {
  required bool above,
}) {
  final actions = ref.read(libraryActionsProvider);
  unawaited(
    runReported(
      context,
      'The ${_kindOf(moved)} could not be moved',
      () => actions.arrange(moved, beside, above: above),
    ),
  );
}

/// Moves [page] into [section], as [LibraryActions.moveInto] does, saying so
/// if it cannot be.
void moveIntoReported(
  BuildContext context,
  WidgetRef ref,
  PageRef page,
  Section section,
) {
  final actions = ref.read(libraryActionsProvider);
  unawaited(
    runReported(
      context,
      'The page could not be moved',
      () => actions.moveInto(page, section),
    ),
  );
}

/// Asks for a name, returning it trimmed, or null if the dialog is
/// cancelled or left empty.
Future<String?> promptForName(
  BuildContext context, {
  required String title,
  required String hint,
  String initial = '',
  String action = 'Create',
}) async {
  final name = await showAppDialog<String>(
    context: context,
    builder: (context) =>
        _NameDialog(title: title, hint: hint, initial: initial, action: action),
  );
  final trimmed = name?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

/// What [node] is called: a notebook, a section or a page.
String _kindOf(TreeNode node) => switch (node) {
  Notebook() => 'notebook',
  Section() => 'section',
  FileRef() => 'file',
  _ => 'page',
};

/// Moves [node], and everything in it, to the bin, saying so, with a way
/// to put it back. Nothing is lost by deleting, so nothing asks first.
Future<void> deleteToBin(BuildContext context, WidgetRef ref, TreeNode node) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final actions = ref.read(libraryActionsProvider);
  final kind = _kindOf(node);
  return runReported(
    context,
    'The $kind could not be moved to the bin',
    () async {
      await actions.delete(node);
      if (messenger == null || !messenger.mounted) return;
      messenger.showUndoable(
        '“${displayTitle(node)}” is in the bin.',
        reportedly(
          messenger.context,
          'The $kind could not be put back',
          () => actions.restore(node),
        ),
      );
    },
  );
}

/// The dialog behind [promptForName].
///
/// It owns its controller rather than borrowing the caller's: `showDialog`
/// completes as soon as the route pops, but the dialog keeps rebuilding through
/// its exit animation, so a controller disposed by the caller would be used
/// after disposal.
class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.hint,
    required this.initial,
    required this.action,
  });

  final String title;
  final String hint;
  final String initial;
  final String action;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  // The name there already is selected, so typing replaces it.
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initial.length,
        );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GlassDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: InputDecoration(hintText: widget.hint),
      onSubmitted: (value) => Navigator.of(context).pop(value),
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: Text(widget.action),
      ),
    ],
  );
}
