import 'dart:async';

import 'package:aantekening/src/commands/app_command.dart';
import 'package:aantekening/src/commands/editor_keys.dart';
import 'package:aantekening/src/commands/fuzzy.dart';
import 'package:aantekening/src/commands/key_chord.dart';
import 'package:aantekening/src/commands/shortcuts.dart';
import 'package:aantekening/src/look/appearance.dart';
import 'package:aantekening/src/look/chalk.dart';
import 'package:aantekening/src/look/chooser.dart';
import 'package:aantekening/src/look/controls.dart';
import 'package:aantekening/src/look/panel.dart';
import 'package:aantekening/src/look/tones.dart';
import 'package:aantekening/src/modes/editor_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('fuzzyScore', () {
    test('finds letters in order, and nothing out of order', () {
      expect(fuzzyScore('npg', 'New page'), isNotNull);
      expect(fuzzyScore('gpn', 'New page'), isNull);
      expect(fuzzyScore('', 'anything'), 0);
    });

    test('prefers the starts of words, and shorter names', () {
      expect(
        fuzzyScore('np', 'New page'),
        greaterThan(fuzzyScore('np', 'Snapping')!),
      );
      expect(
        fuzzyScore('mech', 'Mechanics'),
        greaterThan(fuzzyScore('mech', 'Quantum mechanics')!),
      );
    });

    test('ignores case and spaces', () {
      expect(fuzzyScore('NEW PAGE', 'new page'), isNotNull);
    });

    test('finds the start of a word past the same letters inside one', () {
      // "cal" in "Local" first, in "calculus" better.
      expect(
        fuzzyScore('cal', 'Local calculus'),
        fuzzyScore('cal', 'Lxxxx calculus'),
      );
      expect(
        fuzzyScore('cal', 'Local calculus'),
        greaterThan(fuzzyScore('cal', 'Notes on calculus')!),
      );
    });
  });

  group('KeyChord', () {
    const chord = KeyChord(LogicalKeyboardKey.keyP, control: true, shift: true);

    test('is written as it is typed', () {
      expect(chord.label, 'Ctrl+Shift+P');
      expect(
        const KeyChord(LogicalKeyboardKey.arrowUp, alt: true).label,
        'Alt+Up',
      );
    });

    test('is saved and read back', () {
      expect(KeyChord.decode(chord.encode()), chord);
      expect(KeyChord.decode('not a chord'), isNull);
      expect(KeyChord.decode(3), isNull);
    });

    test('works anywhere only with a modifier, or as a function key', () {
      expect(chord.worksAnywhere, isTrue);
      expect(const KeyChord(LogicalKeyboardKey.keyP).worksAnywhere, isFalse);
      expect(const KeyChord(LogicalKeyboardKey.f2).worksAnywhere, isTrue);
    });
  });

  group('ShortcutBindings', () {
    const bindings = ShortcutBindings();
    const ctrlK = KeyChord(LogicalKeyboardKey.keyK, control: true);

    test('start with every command\'s own shortcuts', () {
      for (final command in AppCommand.values) {
        expect(bindings.of(command), command.defaults);
      }
      expect(
        bindings.commandFor(
          const KeyChord(LogicalKeyboardKey.keyP, control: true),
        ),
        AppCommand.goTo,
      );
    });

    test('give no two commands the same chord', () {
      final seen = <KeyChord, AppCommand>{};
      for (final command in AppCommand.values) {
        for (final chord in command.defaults) {
          expect(seen[chord], isNull, reason: '$chord: $command');
          seen[chord] = command;
        }
      }
    });

    test('leave to typing the chords it takes', () {
      const ctrlMinus = KeyChord(LogicalKeyboardKey.minus, control: true);
      expect(EditorKey.reserved, contains(ctrlMinus));
      expect(caughtAnywhere(ctrlMinus), isFalse, reason: 'strikethrough');
      expect(
        caughtAnywhere(const KeyChord(LogicalKeyboardKey.keyP, control: true)),
        isTrue,
      );
      expect(caughtAnywhere(const KeyChord(LogicalKeyboardKey.keyP)), isFalse);
      expect(
        caughtAnywhere(EditorKey.showTab.chords.first),
        isTrue,
        reason: 'the window shows a tab',
      );
    });

    test('take a chord from the command that had it', () {
      final ctrlP = AppCommand.goTo.defaults.first;
      final changed = bindings.binding(AppCommand.settings, <KeyChord>[ctrlP]);
      expect(changed.commandFor(ctrlP), AppCommand.settings);
      expect(changed.of(AppCommand.goTo), isEmpty);
      expect(changed.isDefault(AppCommand.goTo), isFalse);

      final reset = changed.resetting(AppCommand.goTo);
      expect(reset.commandFor(ctrlP), AppCommand.goTo);
      expect(reset.of(AppCommand.settings), isEmpty);
    });

    test('forget a change put back as it was', () {
      final changed = bindings
          .binding(AppCommand.settings, <KeyChord>[ctrlK])
          .binding(AppCommand.settings, AppCommand.settings.defaults);
      expect(changed.allDefault, isTrue);
    });

    test('are saved and read back, leniently', () {
      final changed = bindings.binding(AppCommand.graph, <KeyChord>[ctrlK]);
      final read = ShortcutBindings.fromJson(<String, Object?>{
        ...changed.toJson(),
        'no such command': <String>['c:1'],
        AppCommand.search.name: <Object?>['garbage', 7],
      });
      expect(read.of(AppCommand.graph), <KeyChord>[ctrlK]);
      expect(read.of(AppCommand.search), isEmpty);
      expect(ShortcutBindings.fromJson('nonsense').allDefault, isTrue);
    });

    test('write tooltips with their keys', () {
      expect(bindings.tooltip(AppCommand.newTab), 'New tab  (Ctrl+T)');
      expect(
        bindings.tooltip(AppCommand.zoomIn, describe: true),
        'Zoom in  (Ctrl+= or Ctrl++)\nOr Ctrl and scroll',
      );
      expect(bindings.tooltip(AppCommand.fitPage), 'Fit page');
    });
  });

  group('Appearance', () {
    test('is saved and read back', () {
      final appearance = const Appearance().copyWith(scale: 1.25);
      expect(Appearance.fromJson(appearance.toJson()), appearance);
    });

    test('reads what it does not understand as it starts', () {
      expect(Appearance.fromJson(null), const Appearance());
      expect(
        Appearance.fromJson(<String, Object?>{'scale': 7}),
        const Appearance(),
      );
    });

    test('reads the size alone of what older versions kept', () {
      // Light or dark, colours, an accent, a typeface, glass, grain and
      // motion were chosen before the one look (ADR 61).
      expect(
        Appearance.fromJson(<String, Object?>{
          'mode': 'light',
          'light': <String, Object?>{'base': 0xFFFFFFFF, 'text': 0xFF111111},
          'accent': 0xFF3A6BFF,
          'accentOn': true,
          'font': 'mono',
          'scale': 1.1,
          'grain': 0.4,
          'frosted': true,
          'motion': 2,
        }),
        const Appearance(scale: 1.1),
      );
    });
  });

  group('LevelSlider', () {
    testWidgets('is set by pressing, dragging and the arrow keys', (
      tester,
    ) async {
      var level = 0.5;
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: StatefulBuilder(
              builder: (context, setState) => LevelSlider(
                label: 'Level',
                value: level,
                width: 200,
                onChanged: (value) => setState(() => level = value),
              ),
            ),
          ),
        ),
      );
      final slider = find.byType(LevelSlider);

      await tester.tapAt(tester.getTopLeft(slider) + const Offset(50, 12));
      expect(level, closeTo(0.25, 1e-9));
      await tester.dragFrom(
        tester.getTopLeft(slider) + const Offset(50, 12),
        const Offset(500, 0),
      );
      expect(level, 1, reason: 'no further than its end');

      await tester.tap(slider);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(level, closeTo(0.45, 1e-9));
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(level, 0);
    });
  });

  group('Panel', () {
    testWidgets('is solid board within a rule, square, with no shadow', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PanelDialog(content: SizedBox(width: 40, height: 20)),
        ),
      );
      final panel = tester.getSize(find.byType(Panel));
      expect(panel.width, PanelDialog.minWidth);
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(Panel),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, Chalk.board);
      expect(decoration.borderRadius, isNull);
      expect(decoration.boxShadow, isNull);
      expect((decoration.border! as Border).top.color, Chalk.dim);
      expect(
        find.descendant(
          of: find.byType(Panel),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
        reason: 'nothing beneath it is let through',
      );
    });
  });

  group('Chooser', () {
    testWidgets('takes Enter typed as it opened once it has choices', (
      tester,
    ) async {
      final later = Completer<List<String>>();
      final offered = FutureProvider<List<String>>((ref) => later.future);
      final taken = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => unawaited(
                  showChooser(
                    context,
                    choicesFor: (ref, typed) => <Choice>[
                      for (final title
                          in ref.watch(offered).value ?? const <String>[])
                        if (title.startsWith(typed))
                          Choice(title: title, run: () => taken.add(title)),
                    ],
                    titleFor: (_) => '',
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      final button = tester.widget<TextButton>(find.byType(TextButton));
      // Typed as it opens, before what it offers is read.
      button.onPressed!();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();
      expect(find.byType(Chooser), findsOneWidget);

      later.complete(<String>['alpha', 'beta']);
      await tester.pumpAndSettle();
      expect(taken, <String>['beta']);
      expect(find.byType(Chooser), findsNothing);
    });

    testWidgets('matches what is typed once, however far the arrows move', (
      tester,
    ) async {
      var matched = 0;
      final taken = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => unawaited(
                  showChooser(
                    context,
                    choicesFor: (ref, typed) {
                      matched++;
                      return <Choice>[
                        for (final title in <String>['alpha', 'beta', 'gamma'])
                          if (title.contains(typed))
                            Choice(title: title, run: () => taken.add(title)),
                      ];
                    },
                    titleFor: (_) => '',
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final before = matched;

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(matched, before);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(taken, <String>['gamma']);
    });
  });

  group('The chalk palette', () {
    test('sets text on the board as it reads', () {
      // Dim is for what nobody has to read: a little less.
      expect(contrastBetween(Chalk.dim, Chalk.board), greaterThanOrEqualTo(4));
      for (final colour in <Color>[
        Chalk.chalk,
        Chalk.bright,
        Chalk.red,
        Chalk.yellow,
        Chalk.green,
        Chalk.blue,
        Chalk.teal,
        Chalk.pink,
      ]) {
        expect(
          contrastBetween(colour, Chalk.board),
          greaterThanOrEqualTo(4.5),
          reason: '$colour',
        );
      }
    });

    test('makes its colours dark enough for the white paper', () {
      for (final colour in <Color>[
        PaperChalk.ink,
        PaperChalk.grey,
        PaperChalk.blue,
        PaperChalk.green,
        PaperChalk.red,
        PaperChalk.yellow,
        PaperChalk.pink,
      ]) {
        expect(
          contrastBetween(colour, PaperChalk.paper),
          greaterThanOrEqualTo(4.5),
          reason: '$colour',
        );
      }
    });

    test('puts readable text on what is bright', () {
      const tones = Tones();
      expect(
        contrastBetween(tones.onEmphasis, tones.emphasis),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('gives each mode its colour, on the board and on the paper', () {
      expect(EditorMode.insert.colour, Chalk.green);
      expect(EditorMode.select.colour, Chalk.yellow);
      expect(EditorMode.draw.colour, Chalk.pink);
      expect(EditorMode.normal.colour, Chalk.bright);
      for (final mode in EditorMode.values) {
        expect(
          contrastBetween(mode.paperColour, PaperChalk.paper),
          greaterThanOrEqualTo(4.5),
          reason: mode.label,
        );
      }
    });

    test('sets a heading all in small caps, spaced', () {
      const heading = Lettering.heading;
      expect(heading.fontFamily, Lettering.serif);
      expect(heading.fontSize, 18);
      expect(heading.color, Chalk.bright);
      expect(heading.fontFeatures, Lettering.smallCaps);
      expect(heading.letterSpacing, closeTo(1.8, 1e-9));
    });
  });
}
