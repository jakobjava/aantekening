/// How formulas are typed and typeset: when a source is typed in a window,
/// and the commands and TikZ styles every formula is given.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/text/formula_preamble.dart';
import '../editor/text/formula_window.dart';
import '../look/fields.dart';
import '../look/palette.dart';
import 'setting_rows.dart';

/// The formulas page of the settings.
class FormulaSettings extends ConsumerStatefulWidget {
  const FormulaSettings({super.key});

  @override
  ConsumerState<FormulaSettings> createState() => _FormulaSettingsState();
}

class _FormulaSettingsState extends ConsumerState<FormulaSettings> {
  late final TextEditingController _source = TextEditingController(
    text: ref.read(formulaPreambleSourceProvider),
  );
  final FocusNode _typing = FocusNode(debugLabel: 'preamble');

  @override
  void dispose() {
    _source.dispose();
    _typing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final leftOver = ref.watch(
      formulaPreambleProvider.select((preamble) => preamble.leftOver),
    );
    final window = ref.watch(formulaWindowProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SettingsSection(
          title: 'Source window',
          description:
              'A formula\'s source is typed beneath its line until it grows '
              'longer than this, and then in a window of its own; it goes '
              'back beneath its line once it is '
              '${FormulaWindow.margin} characters shorter. A source on more '
              'than one line is always typed in the window.',
          children: <Widget>[
            LevelRow(
              label: 'Longer than',
              value: window.opensPast,
              least: FormulaWindow.least,
              most: FormulaWindow.most,
              step: 10,
              said: (characters) => '$characters characters',
              onChanged: ref.read(formulaWindowProvider.notifier).set,
            ),
          ],
        ),
        SettingsSection(
          title: 'Preamble',
          description:
              'Commands and styles every formula is typeset with, as at the '
              r'top of a LaTeX document: \newcommand, \DeclareMathOperator '
              r'and \def, and \tikzset for TikZ pictures. A formula keeps '
              'what it says written in it; one brought in as LaTeX can also '
              'use physics, mhchem and siunitx.',
          children: <Widget>[
            SettingField(
              id: 'Preamble',
              focus: _typing,
              child: CodeField(
                controller: _source,
                focusNode: _typing,
                minLines: 8,
                maxLines: 16,
                hint:
                    '\\newcommand{\\Rn}{\\mathbb{R}^n}\n'
                    '\\DeclareMathOperator{\\sgn}{sgn}\n'
                    '\\tikzset{dot/.style={circle, fill, inner sep=1.5pt}}',
                onChanged: ref.read(formulaPreambleSourceProvider.notifier).set,
              ),
            ),
            if (leftOver.isNotEmpty)
              SettingBlock(
                child: Text(
                  'Not read, being neither a command nor a style: $leftOver',
                  style: Lettering.aside,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
