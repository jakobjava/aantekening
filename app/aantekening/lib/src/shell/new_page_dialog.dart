/// Starting a page: as one paper without end, or as sheets — and, as
/// sheets, on what paper.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/sheet_choices.dart';
import '../look/controls.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/panel_dialog.dart';
import '../look/tones.dart';
import '../reported.dart';
import 'library_actions.dart';
import 'new_page_choice.dart';

/// Asks whether the page to make is one paper or sheets, and on what paper,
/// then makes it at the end of [sectionId] — or of [parentId]'s subpages —
/// and opens it. The choice last made is offered first: Enter makes another
/// such page.
Future<void> createChosenPage(
  BuildContext context,
  WidgetRef ref, {
  required String sectionId,
  String? parentId,
}) => runReported(context, 'The page could not be made', () async {
  final choice = await showAppDialog<NewPageChoice>(
    context: context,
    builder: (context) =>
        NewPageDialog(initial: ref.read(newPageChoiceProvider)),
  );
  if (choice == null) return;
  ref.read(newPageChoiceProvider.notifier).remember(choice);
  await ref
      .read(libraryActionsProvider)
      .createPage(
        sectionId: sectionId,
        parentId: parentId,
        canvas: choice.canvas,
      );
});

/// The dialog behind [createChosenPage].
class NewPageDialog extends StatefulWidget {
  const NewPageDialog({required this.initial, super.key});

  final NewPageChoice initial;

  @override
  State<NewPageDialog> createState() => _NewPageDialogState();
}

class _NewPageDialogState extends State<NewPageDialog> {
  late NewPageChoice _choice = widget.initial;

  void _set(NewPageChoice choice) => setState(() => _choice = choice);

  void _create() => Navigator.of(context).pop(_choice);

  @override
  Widget build(BuildContext context) {
    final pages = _choice.layout == NoteLayout.pages;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.enter): _create,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): _create,
        const SingleActivator(LogicalKeyboardKey.keyC): () =>
            _set(_choice.copyWith(layout: NoteLayout.canvas)),
        const SingleActivator(LogicalKeyboardKey.keyP): () =>
            _set(_choice.copyWith(layout: NoteLayout.pages)),
      },
      child: PanelDialog(
        title: 'New page',
        fromTop: true,
        width: SheetTemplatePicker.wide,
        padding: const EdgeInsets.symmetric(vertical: Sizes.panelPadding),
        // Scrolled where the window is too small for all of it.
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Sizes.panelPadding,
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final layout in NoteLayout.values) ...<Widget>[
                        if (layout != NoteLayout.values.first)
                          const SizedBox(width: 8),
                        Expanded(
                          child: _LayoutCard(
                            layout: layout,
                            selected: layout == _choice.layout,
                            onTap: () => _set(_choice.copyWith(layout: layout)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (pages) ...<Widget>[
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Sizes.panelPadding,
                  ),
                  child: Heading(
                    'Paper',
                    trailing: TabRow<SheetOrientation>(
                      choices: SheetOrientation.values,
                      selected: _choice.orientation,
                      labelOf: (orientation) => orientation.label,
                      onSelected: (orientation) =>
                          _set(_choice.copyWith(orientation: orientation)),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SheetTemplatePicker.around,
                  ),
                  child: SheetTemplatePicker(
                    selected: _choice.template,
                    orientation: _choice.orientation,
                    onSelected: (template) =>
                        _set(_choice.copyWith(template: template)),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: _create,
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}

/// One of the two ways a page is shown, to choose: what it is and what it
/// is like.
class _LayoutCard extends StatelessWidget {
  const _LayoutCard({
    required this.layout,
    required this.selected,
    required this.onTap,
  });

  final NoteLayout layout;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final (key, about) = switch (layout) {
      NoteLayout.canvas => (
        'C',
        'One paper without end, to the right and down: write anywhere.',
      ),
      NoteLayout.pages => (
        'P',
        'Sheets of paper, one after another, added to as the notes grow.',
      ),
    };
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: Corners.sheet,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? tones.selection : null,
            border: Border.all(color: selected ? tones.frame : tones.line),
            borderRadius: Corners.sheet,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      layout.label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  KeyHint(key),
                ],
              ),
              const SizedBox(height: 4),
              Text(about, style: Lettering.aside),
            ],
          ),
        ),
      ),
    );
  }
}
