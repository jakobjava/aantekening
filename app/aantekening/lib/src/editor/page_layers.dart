/// The layers of keys the page offers from the menu: formulas, the sheets and
/// what is printed on them, and the spelling. What is set in samples and with
/// sliders is on its boards.
library;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart' hide BoxShape;
import 'package:aantekening_math/aantekening_math.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../commands/app_command.dart';
import '../commands/shortcuts.dart';
import '../look/line_icon.dart';
import '../look/marks.dart';
import '../look/tones.dart';
import '../modes/mode_keys.dart';
import '../spelling/dictionaries.dart';
import '../spelling/spelling.dart';
import 'page_commands.dart';
import 'text/cheat_sheet.dart';
import 'text/math_syntax.dart';
import 'text/math_templates.dart';
import 'text/text_box_controller.dart';

/// Builds the page's layers of keys from [commands], running what is the
/// window's or the page editor's through [ref]'s command handlers, and
/// opening what asks more — a colour, a typeface — over [context].
class PageLayers {
  const PageLayers(this.commands, this.context, this.ref);

  final PageCommands commands;
  final BuildContext context;
  final WidgetRef ref;

  TextBoxEditorController get _text => commands.text;
  CanvasController get _canvas => commands.canvas;

  /// [key] — or any of [also] — running [command], named as it is, as it
  /// can just now.
  KeyAction command(
    String key,
    AppCommand command, {
    String? label,
    List<String> also = const <String>[],
    LineIcon? icon,
    Widget? note,
    Widget? detail,
    String? field,
    bool listed = true,
  }) {
    final action = ref.read(commandHandlersProvider)[command];
    return KeyAction(
      key,
      label ?? command.label,
      run: () => ref.read(commandHandlersProvider).run(command),
      also: also,
      enabled: action?.isEnabled ?? false,
      icon: icon,
      note: note,
      detail: detail,
      field: field,
      listed: listed,
    );
  }

  // -------------------------------------------------------------- formulas

  /// The key each gallery of formulas is opened with.
  static String _keyOf(MathGallery gallery) => switch (gallery.name) {
    'Fraction' => 'f',
    'Script' => 's',
    'Radical' => 'r',
    'Integral' => 'i',
    'Large operator' => 'o',
    'Bracket' => 'b',
    'Accent' => 'a',
    'Function' => 'u',
    'Matrix' => 'x',
    'Greek' => 'g',
    'Operators' => '+',
    'Relations' => '=',
    'Arrows' => '>',
    _ => '.',
  };

  /// Structures and symbols to put into a formula, the syntax formulas are
  /// typed in, and the cheat sheet.
  KeyLayer math() {
    final state = _text.state;
    KeyAction gallery(MathGallery gallery) => KeyAction(
      _keyOf(gallery),
      gallery.name,
      layer: () => _gallery(gallery),
      preview: _Formula(gallery.icon, size: 13),
    );
    final latexOnly = state.inFormula && state.latexOnly;
    final syntax = latexOnly ? MathMode.latex : ref.read(mathSyntaxProvider);
    return KeyLayer('Formulas', <KeyGroup>[
      KeyGroup(title: 'Structures', <KeyAction>[
        for (final each in MathGalleries.structures) gallery(each),
      ]),
      KeyGroup(title: 'Symbols', <KeyAction>[
        for (final each in MathGalleries.symbols) gallery(each),
      ]),
      KeyGroup(title: 'Formula', <KeyAction>[
        KeyAction(
          'm',
          state.inFormula ? 'Finish the formula' : 'New formula',
          run: commands.onFormula,
        ),
        KeyAction(
          'l',
          syntax == MathMode.latex
              ? 'Typed in LaTeX: switch to Simple'
              : 'Typed simply: switch to LaTeX',
          run: ref.read(mathSyntaxProvider.notifier).toggle,
          enabled: !latexOnly,
        ),
        KeyAction(
          'c',
          'Cheat sheet',
          run: ref.read(cheatSheetProvider.notifier).toggle,
          checked: ref.read(cheatSheetProvider),
        ),
      ]),
    ]);
  }

  KeyLayer _gallery(MathGallery gallery) {
    final keys = galleryKeys(gallery.templates.length);
    return KeyLayer.of(gallery.name, tiles: true, <KeyAction>[
      for (final (index, template) in gallery.templates.indexed)
        KeyAction(
          keys[index],
          template.name,
          run: () => commands.onMathInsert(template),
          preview: _Formula(template.preview),
        ),
    ]);
  }

  // ---------------------------------------------------------------- sheets

  /// The sheets a page is shown as.
  KeyLayer sheets() => KeyLayer.of('Sheets', <KeyAction>[
    KeyAction(
      'l',
      'Show this page as sheets',
      run: () => ref.read(commandHandlersProvider).run(AppCommand.pageLayout),
      icon: LineIcon.sheets,
    ),
  ]);

  /// What is printed on [sheet], and the choice to print it on every sheet.
  KeyLayer paper(int sheet) {
    final sheets = _canvas.document.canvas.sheetsShown!;
    final current = sheets.templates[sheet];
    final keys = galleryKeys(
      SheetTemplate.values.length,
      taken: const <String>{'e'},
    );
    return KeyLayer.of('Paper of sheet ${sheet + 1}', tiles: true, <KeyAction>[
      for (final (index, template) in SheetTemplate.values.indexed)
        KeyAction(
          keys[index],
          template.label,
          run: () => _canvas.setSheetTemplate(template, sheet: sheet),
          checked: template == current,
          preview: SheetThumbnail(
            template: template,
            width: 24,
            size: sheets.size,
            orientation: sheets.orientationOf(sheet),
          ),
        ),
      KeyAction(
        'e',
        '${current.label} on every sheet',
        run: () => _canvas.setSheetTemplate(current),
        enabled: sheets.templates.any((each) => each != current),
        preview: Mark(MarkShape.check, color: context.tones.muted),
      ),
    ]);
  }

  // -------------------------------------------------------------- spelling

  /// Checking the spelling, and the languages it is checked in.
  KeyLayer spelling() {
    final state = ref.read(spellingProvider);
    final installed =
        ref.read(installedDictionariesProvider).value ??
        const <InstalledDictionary>[];
    final keys = galleryKeys(installed.length, taken: const <String>{'s', 'd'});
    return KeyLayer('Spelling', <KeyGroup>[
      KeyGroup(<KeyAction>[
        KeyAction(
          's',
          'Check spelling',
          run: () => ref.read(commandHandlersProvider).run(AppCommand.spelling),
          checked: state.enabled,
        ),
        command('d', AppCommand.dictionaries, label: 'Dictionaries …'),
      ]),
      KeyGroup(title: 'Languages', <KeyAction>[
        for (final (index, dictionary) in installed.indexed)
          KeyAction(
            keys[index],
            dictionary.name,
            run: () => ref
                .read(spellingProvider.notifier)
                .useLanguage(
                  dictionary.code,
                  used: !state.languages.contains(dictionary.code),
                ),
            checked: state.languages.contains(dictionary.code),
            stays: true,
          ),
      ]),
    ]);
  }
}

/// [latex], typeset small in the text's colour.
class _Formula extends StatelessWidget {
  const _Formula(this.latex, {this.size = 16});

  final String latex;
  final double size;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: MathView(
      source: latex,
      mode: MathMode.latex,
      displayStyle: false,
      textStyle: TextStyle(fontSize: size, color: context.tones.text),
    ),
  );
}
