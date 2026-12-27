/// The settings: how the app looks, how it is laid out, how the pen draws,
/// its shortcuts, formulas, the languages spelling is checked in and where
/// the notes are kept, each on a page of its own.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../look/controls.dart';
import '../look/floating_pane.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/panel.dart';
import 'about_settings.dart';
import 'appearance_settings.dart';
import 'files_settings.dart';
import 'formula_settings.dart';
import 'keyboard_settings.dart';
import 'layout_settings.dart';
import 'pen_settings.dart';
import 'spelling_settings.dart';

/// A page of the settings.
enum SettingsPage {
  appearance('Appearance'),
  layout('Layout'),
  pen('Pen'),
  keyboard('Keyboard'),
  formulas('Formulas'),
  spelling('Spelling'),
  files('Files'),
  about('About');

  const SettingsPage(this.label);

  final String label;
}

/// Opens the settings at [page], over the window.
Future<void> showSettings(
  BuildContext context, {
  SettingsPage page = SettingsPage.appearance,
}) => showAppDialog<void>(
  context: context,
  builder: (context) => SettingsView(initial: page),
);

/// The settings: their pages down the left, the page open beside them.
class SettingsView extends StatefulWidget {
  const SettingsView({this.initial = SettingsPage.appearance, super.key});

  final SettingsPage initial;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late SettingsPage _page = widget.initial;

  void _step(int by) {
    const pages = SettingsPage.values;
    setState(
      () => _page = pages[(_page.index + by).clamp(0, pages.length - 1)],
    );
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
        const SingleActivator(LogicalKeyboardKey.pageDown, control: true): () =>
            _step(1),
        const SingleActivator(LogicalKeyboardKey.pageUp, control: true): () =>
            _step(-1),
      },
      child: FocusScope(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: FloatingPane(
            pane: Pane.settings,
            natural: (area) => BoxConstraints.tight(
              Size(math.min(area.width, 880), math.min(area.height, 680)),
            ),
            position: (area, size) => Offset(
              (area.width - size.width) / 2,
              (area.height - size.height) / 2,
            ),
            minSize: const Size(420, 320),
            child: Panel(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final narrow = constraints.maxWidth < 640;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      PaneDragArea(
                        child: PaneHeader(
                          title: 'Settings',
                          keys: const <String>[
                            'Ctrl+Page Up/Down  another page',
                            'Esc  close',
                          ],
                          onClose: () => Navigator.of(context).pop(),
                        ),
                      ),
                      Expanded(
                        child: narrow
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  _PageTabs(
                                    page: _page,
                                    onPicked: (page) =>
                                        setState(() => _page = page),
                                  ),
                                  const Divider(),
                                  Expanded(child: _PageBody(page: _page)),
                                ],
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  SizedBox(
                                    width: 180,
                                    child: _PageList(
                                      page: _page,
                                      onPicked: (page) =>
                                          setState(() => _page = page),
                                    ),
                                  ),
                                  const VerticalDivider(width: 1),
                                  Expanded(child: _PageBody(page: _page)),
                                ],
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageList extends StatelessWidget {
  const _PageList({required this.page, required this.onPicked});

  final SettingsPage page;
  final ValueChanged<SettingsPage> onPicked;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(Sizes.panelRows),
    children: <Widget>[
      for (final each in SettingsPage.values)
        RowTile(
          selected: each == page,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          title: Text(each.label),
          onTap: () => onPicked(each),
        ),
    ],
  );
}

/// The pages as a row, where the window is too narrow for a list beside.
class _PageTabs extends StatelessWidget {
  const _PageTabs({required this.page, required this.onPicked});

  final SettingsPage page;
  final ValueChanged<SettingsPage> onPicked;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: TabRow<SettingsPage>(
      choices: SettingsPage.values,
      selected: page,
      labelOf: (page) => page.label,
      onSelected: onPicked,
    ),
  );
}

class _PageBody extends StatelessWidget {
  const _PageBody({required this.page});

  final SettingsPage page;

  /// No name over it: the list beside it says which page it is. Its rows
  /// begin [Sizes.band] further in, for the band behind one pointed at.
  @override
  Widget build(BuildContext context) => ListView(
    key: PageStorageKey<SettingsPage>(page),
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
    children: <Widget>[
      switch (page) {
        SettingsPage.appearance => const AppearanceSettings(),
        SettingsPage.layout => const LayoutSettings(),
        SettingsPage.pen => const PenSettingsPage(),
        SettingsPage.keyboard => const KeyboardSettings(),
        SettingsPage.formulas => const FormulaSettings(),
        SettingsPage.spelling => const SpellingSettingsPage(),
        SettingsPage.files => const FilesSettings(),
        SettingsPage.about => const AboutSettings(),
      },
    ],
  );
}

/// Something in the settings that is not a row — a path, a few buttons, a
/// field — lined up with the words of the rows round it.
class SettingBlock extends StatelessWidget {
  const SettingBlock({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Sizes.band, vertical: 4),
    child: child,
  );
}

/// A part of a settings page, under a heading: rows, each with how it is set
/// at its right.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    required this.title,
    required this.children,
    this.description,
    this.action,
    super.key,
  });

  final String title;
  final String? description;

  /// Beside the heading: resetting what is below it, say.
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Sizes.partGap),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sizes.band),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Heading(title, trailing: action),
              if (description case final description?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(description, style: Lettering.aside),
                ),
            ],
          ),
        ),
        ...children,
      ],
    ),
  );
}
