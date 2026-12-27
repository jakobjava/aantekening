/// The settings, beside the page they change (ADR 74): how the app looks, how
/// the pen draws, its shortcuts, formulas, the languages spelling is checked in
/// and where the notes are kept, each on a page of its own.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../layer/field_cursor.dart';
import '../look/here.dart';
import '../look/line_icon.dart';
import '../look/palette.dart';
import '../modes/mode_keys.dart';
import '../shell/side_pane.dart';
import '../shell/tabs.dart';
import 'about_settings.dart';
import 'appearance_settings.dart';
import 'files_settings.dart';
import 'formula_settings.dart';
import 'keyboard_settings.dart';
import 'pen_settings.dart';
import 'setting_rows.dart';
import 'spelling_settings.dart';

/// A page of the settings.
enum SettingsPage {
  appearance('Appearance', LineIcon.view),
  pen('Pen', LineIcon.draw),
  keyboard('Keyboard', LineIcon.keys),
  formulas('Formulas', LineIcon.math),
  spelling('Spelling', LineIcon.spelling),
  files('Files', LineIcon.sheets),
  about('About', LineIcon.about);

  const SettingsPage(this.label, this.icon);

  final String label;
  final LineIcon icon;
}

/// Which page of the settings is open, and whether the cursor is [within] it
/// rather than on the list of them; kept until the app closes.
typedef SettingsPlace = ({SettingsPage page, bool within});

class SettingsShown extends Notifier<SettingsPlace> {
  @override
  SettingsPlace build() => (page: SettingsPage.appearance, within: false);

  void show(SettingsPage page, {bool within = false}) =>
      state = (page: page, within: within);
}

final settingsShownProvider = NotifierProvider<SettingsShown, SettingsPlace>(
  SettingsShown.new,
);

/// Shows the settings beside the page, open at [page].
void showSettings(WidgetRef ref, SettingsPage page) {
  ref.read(settingsShownProvider.notifier).show(page, within: true);
  ref.read(tabsProvider.notifier).showPane(SidePane.settings);
}

/// The settings, with the keys while [active]: the list of their pages, and
/// the rows of the one open. j and k go along either, l into the page and h
/// back to the list; on a row `,` and `.` choose the one before or after, a
/// digit one of them, and Enter does what there is to do.
class SettingsPane extends ConsumerStatefulWidget {
  const SettingsPane({required this.active, super.key});

  final bool active;

  @override
  ConsumerState<SettingsPane> createState() => _SettingsPaneState();
}

class _SettingsPaneState extends ConsumerState<SettingsPane> {
  /// Less wide than this the pages are along the top rather than down the left.
  static const double _narrow = 470;

  late final FieldCursor _pages = FieldCursor(
    at: ref.read(settingsShownProvider).page.name,
  );

  /// The cursor on each page, where it was left.
  final Map<SettingsPage, FieldCursor> _rows = <SettingsPage, FieldCursor>{};
  final ScrollController _along = ScrollController();
  bool _isNarrow = false;

  SettingsPlace get _place => ref.read(settingsShownProvider);
  FieldCursor get _on => _rows[_place.page] ??= FieldCursor();
  SettingDoes get _does => switch (_on.about) {
    final SettingDoes does => does,
    _ => const SettingDoes(),
  };

  @override
  void dispose() {
    _pages.dispose();
    for (final cursor in _rows.values) {
      cursor.dispose();
    }
    _along.dispose();
    super.dispose();
  }

  void _show(SettingsPage page, {bool? within}) => ref
      .read(settingsShownProvider.notifier)
      .show(page, within: within ?? _place.within);

  void _turn(int by) {
    const pages = SettingsPage.values;
    _show(pages[(_place.page.index + by).clamp(0, pages.length - 1)]);
  }

  void _within({required bool within}) => _show(_place.page, within: within);

  /// Goes [way] among the rows; past the last of them the page is moved, and
  /// to the left of them is the list.
  void _go(AxisDirection way) {
    final cursor = _on;
    final from = cursor.at;
    cursor.move(way);
    if (from != null && cursor.at != from) return;
    switch (way) {
      case AxisDirection.left:
        _within(within: false);
      case AxisDirection.up when _isNarrow && from != null:
        _within(within: false);
      case AxisDirection.up || AxisDirection.down:
        if (!_along.hasClients) return;
        final position = _along.position;
        unawaited(
          position.animateTo(
            (position.pixels + (way == AxisDirection.up ? -90 : 90)).clamp(
              position.minScrollExtent,
              position.maxScrollExtent,
            ),
            duration: Motion.glide,
            curve: Motion.ease,
          ),
        );
      case AxisDirection.right:
        break;
    }
  }

  KeyLayer _keys() {
    final within = _place.within;
    final does = within ? _does : const SettingDoes();
    KeyAction go(
      String key,
      String arrow,
      AxisDirection way, {
      String? label,
      String? written,
    }) => KeyAction(
      key,
      label ?? '',
      written: written,
      listed: label != null,
      also: <String>[arrow],
      counted: true,
      run: () => _go(way),
    );
    return KeyLayer.of('Settings', <KeyAction>[
      if (within) ...<KeyAction>[
        go(
          'j',
          ModeKey.down,
          AxisDirection.down,
          label: 'along them',
          written: 'j k',
        ),
        go('k', ModeKey.up, AxisDirection.up),
        go('h', ModeKey.left, AxisDirection.left, label: 'back to the pages'),
        go('l', ModeKey.right, AxisDirection.right),
        KeyAction(ModeKey.enter, 'do it, or the next', run: _on.enter),
        KeyAction(
          '.',
          'less and more',
          written: ', .',
          run: () => does.step?.call(1),
          enabled: does.step != null,
        ),
        KeyAction(
          ',',
          'less',
          run: () => does.step?.call(-1),
          enabled: does.step != null,
          listed: false,
        ),
        KeyAction(
          'x',
          'take away',
          run: () => does.remove?.call(),
          enabled: does.remove != null,
        ),
      ] else ...<KeyAction>[
        KeyAction(
          _isNarrow ? 'l' : 'j',
          'another page',
          written: _isNarrow ? 'h l' : 'j k',
          run: () => _turn(1),
          also: <String>[_isNarrow ? ModeKey.right : ModeKey.down],
          counted: true,
        ),
        KeyAction(
          _isNarrow ? 'h' : 'k',
          'the page before',
          run: () => _turn(-1),
          also: <String>[_isNarrow ? ModeKey.left : ModeKey.up],
          counted: true,
          listed: false,
        ),
        KeyAction(
          _isNarrow ? 'j' : 'l',
          'into it',
          run: () => _within(within: true),
          also: <String>[
            _isNarrow ? ModeKey.down : ModeKey.right,
            ModeKey.enter,
          ],
        ),
      ],
      KeyAction(
        'J',
        'another page',
        written: 'J K',
        run: () => _turn(1),
        counted: true,
        listed: within,
      ),
      KeyAction('K', '', run: () => _turn(-1), counted: true, listed: false),
      KeyAction(
        ModeKey.tab,
        'the pages, or what is on one',
        run: () => _within(within: !_place.within),
        listed: false,
      ),
    ]);
  }

  /// A digit chooses, on a row there is one to choose of.
  bool _digit(String pressed) {
    final number = pressed.length == 1 ? int.tryParse(pressed) : null;
    final choose = _place.within ? _does.choose : null;
    if (number == null || number == 0 || choose == null) return false;
    choose(number - 1);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final (:page, :within) = ref.watch(settingsShownProvider);
    ref.listen(settingsShownProvider, (before, next) {
      if (before?.page == next.page) return;
      _pages
        ..put(next.page.name)
        ..show();
    });
    return SidePaneFrame(
      pane: SidePane.settings,
      active: widget.active,
      keys: _keys,
      onKey: _digit,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _isNarrow =
              constraints.maxWidth <
              MediaQuery.textScalerOf(context).scale(_narrow);
          final list = _PageList(
            cursor: _pages,
            along: _isNarrow,
            lit: widget.active && !within,
            page: page,
            onPicked: (page) => _show(page, within: false),
          );
          final body = _Page(
            page: page,
            cursor: _rows[page] ??= FieldCursor(),
            within: widget.active && within,
            scroll: _along,
            onTaken: (id) {
              _on.put(id);
              _within(within: true);
            },
          );
          return _isNarrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    list,
                    const Divider(),
                    Expanded(child: body),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(
                      width: MediaQuery.textScalerOf(context).scale(156),
                      child: list,
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: body),
                  ],
                );
        },
      ),
    );
  }
}

/// The pages, each with its icon: down the left, or [along] the top. The one
/// open is on the band of the cursor while that is there, [lit], and else on a
/// quiet one.
class _PageList extends StatelessWidget {
  const _PageList({
    required this.cursor,
    required this.along,
    required this.lit,
    required this.page,
    required this.onPicked,
  });

  final FieldCursor cursor;
  final bool along;
  final bool lit;
  final SettingsPage page;
  final ValueChanged<SettingsPage> onPicked;

  static void _quiet(Canvas canvas, RRect band, Color here) =>
      canvas.drawRRect(band, Paint()..color = Palette.picked);
  static void _none(Canvas canvas, RRect band, Color here) {}

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      for (final each in SettingsPage.values)
        CursorSpot(
          id: each.name,
          onEnter: () => onPicked(each),
          builder: (context, {required here}) => Semantics(
            button: true,
            selected: each == page,
            child: InkWell(
              onTap: () => onPicked(each),
              canRequestFocus: false,
              hoverColor: each == page ? Colors.transparent : null,
              borderRadius: Corners.row,
              child: Container(
                constraints: BoxConstraints(minHeight: along ? 28 : 34),
                padding: EdgeInsets.symmetric(horizontal: along ? 8 : 10),
                child: Row(
                  mainAxisSize: along ? MainAxisSize.min : MainAxisSize.max,
                  children: <Widget>[
                    LineIconView(
                      each.icon,
                      colour: each == page ? Palette.text : Palette.quiet,
                    ),
                    SizedBox(width: along ? 7 : 10),
                    Flexible(
                      child: Text(
                        each.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: CursorField(
        cursor: cursor,
        child: BandGround(
          fill: lit ? HereBand.paintFill : _quiet,
          edge: lit ? HereBand.paintEdge : _none,
          child: along
              ? Wrap(spacing: 2, runSpacing: 2, children: pages)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 2,
                  children: pages,
                ),
        ),
      ),
    );
  }
}

/// The page open, its name over its rows.
class _Page extends StatelessWidget {
  const _Page({
    required this.page,
    required this.cursor,
    required this.within,
    required this.scroll,
    required this.onTaken,
  });

  final SettingsPage page;
  final FieldCursor cursor;
  final bool within;
  final ScrollController scroll;
  final ValueChanged<String> onTaken;

  static void _none(Canvas canvas, RRect band, Color here) {}

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: PageStorageKey<SettingsPage>(page),
    controller: scroll,
    padding: const EdgeInsets.fromLTRB(10, 14, 10, 16),
    child: SettingRowsScope(
      within: within,
      onTaken: onTaken,
      child: CursorField(
        cursor: cursor,
        child: BandGround(
          fill: within ? HereBand.paintFill : _none,
          edge: within ? HereBand.paintEdge : _none,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Sizes.band,
                  0,
                  Sizes.band,
                  8,
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    page.label,
                    style: Lettering.heading.copyWith(
                      fontSize: Lettering.line,
                      height: Lettering.lineHeight,
                    ),
                  ),
                ),
              ),
              switch (page) {
                SettingsPage.appearance => const AppearanceSettings(),
                SettingsPage.pen => const PenSettingsPage(),
                SettingsPage.keyboard => const KeyboardSettings(),
                SettingsPage.formulas => const FormulaSettings(),
                SettingsPage.spelling => const SpellingSettingsPage(),
                SettingsPage.files => const FilesSettings(),
                SettingsPage.about => const AboutSettings(),
              },
            ],
          ),
        ),
      ),
    ),
  );
}
