import 'dart:async';

import 'package:aantekening/src/commands/app_command.dart';
import 'package:aantekening/src/commands/editor_keys.dart';
import 'package:aantekening/src/commands/fuzzy.dart';
import 'package:aantekening/src/commands/key_chord.dart';
import 'package:aantekening/src/commands/shortcuts.dart';
import 'package:aantekening/src/look/appearance.dart';
import 'package:aantekening/src/look/band.dart';
import 'package:aantekening/src/look/chooser.dart';
import 'package:aantekening/src/look/controls.dart';
import 'package:aantekening/src/look/cursor_list.dart';
import 'package:aantekening/src/look/here.dart';
import 'package:aantekening/src/look/marks.dart';
import 'package:aantekening/src/look/palette.dart';
import 'package:aantekening/src/look/panel.dart';
import 'package:aantekening/src/look/panel_dialog.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/look/tones.dart';
import 'package:aantekening/src/look/turning.dart';
import 'package:aantekening/src/modes/editor_mode.dart';
import 'package:flutter/gestures.dart';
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
    testWidgets('a dialog has its cross at the end of its head, however long '
        'its name', (tester) async {
      for (final title in <String>['Tags', 'A name far too long ' * 9]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.desk(),
            home: PanelDialog(
              title: title,
              onClose: () {},
              content: const SizedBox(height: 20),
            ),
          ),
        );
        final panel = tester.getRect(find.byType(Panel));
        expect(panel.width, Sizes.panelWide, reason: title);
        final cross = tester.getRect(find.byType(MarkButton));
        expect(panel.right - cross.right, lessThan(Sizes.panelPadding));
        expect(
          tester.getCenter(find.text(title)).dy,
          closeTo(cross.center.dy, 0.5),
          reason: 'on one middle',
        );
        expect(tester.takeException(), isNull, reason: title);
      }
    });

    testWidgets('letters stand in the middle of a button', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.desk(),
          home: Center(
            child: FilledButton(onPressed: () {}, child: const Text('Done')),
          ),
        ),
      );
      expect(
        tester.getCenter(find.text('Done')).dy,
        closeTo(tester.getCenter(find.byType(FilledButton)).dy, 0.5),
      );
      final style = tester.widget<RichText>(find.byType(RichText)).text.style!;
      expect(
        style.leadingDistribution,
        TextLeadingDistribution.even,
        reason: 'as much above the letters as beneath them',
      );
    });

    testWidgets('floats: solid, with soft corners, an edge and a shadow', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PanelDialog.bare(child: SizedBox(width: 40, height: 20)),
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
      expect(decoration.color, Palette.float);
      expect(decoration.borderRadius, Corners.float);
      expect(decoration.boxShadow, Shadows.float);
      expect((decoration.border! as Border).top.color, Palette.edge);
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

  testWidgets('a sign keeps its size in the middle of a wider place', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Center(
        child: SizedBox(
          width: 18,
          height: 27,
          child: Mark(MarkShape.chevronRight, size: 9),
        ),
      ),
    );
    final drawn = tester.getRect(find.byType(CustomPaint));
    expect(drawn.size, const Size.square(9));
    expect(drawn.center, tester.getRect(find.byType(Mark)).center);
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

  group('The palette', () {
    test('sets text on the dark as it reads', () {
      // Dim is for what nobody has to read: a little less.
      expect(
        contrastBetween(Palette.dim, Palette.base),
        greaterThanOrEqualTo(4),
      );
      for (final colour in <Color>[
        Palette.quiet,
        Palette.text,
        Palette.redWords,
        Palette.blueWords,
        Palette.yellow,
      ]) {
        expect(
          contrastBetween(colour, Palette.float),
          greaterThanOrEqualTo(4.5),
          reason: '$colour',
        );
      }
      // The name of a mode, on the bar.
      for (final mode in EditorMode.values) {
        expect(
          contrastBetween(mode.colour, Palette.side),
          greaterThanOrEqualTo(4.5),
          reason: mode.label,
        );
      }
    });

    test('has marks at full strength that are seen on every grey', () {
      for (final colour in <Color>[
        ...Palette.things,
        Palette.red,
        Palette.yellow,
        Palette.green,
        Palette.blue,
        Palette.purple,
        Palette.pink,
      ]) {
        expect(
          contrastBetween(colour, Palette.float),
          greaterThanOrEqualTo(2.8),
          reason: '$colour',
        );
      }
    });

    test('has a band for the row the keys are on in the colour of any '
        'notebook, on which words are read', () {
      for (final own in <Color>[
        ...Palette.things,
        const Color(0xFF000000),
        const Color(0xFF101A60),
        const Color(0xFFFFFFFF),
      ]) {
        final here = Here.seen(own);
        final band = HereBand.fill(here);
        expect(
          contrastBetween(Palette.text, band),
          greaterThanOrEqualTo(4.5),
          reason: 'words on the band of $own',
        );
        expect(
          contrastBetween(HereBand.edge(here), Palette.float),
          greaterThanOrEqualTo(1.4),
          reason: 'the band of $own on a pane',
        );
      }
    });

    test('makes its colours dark enough for the white paper', () {
      for (final colour in <Color>[
        PaperPalette.ink,
        PaperPalette.grey,
        PaperPalette.blue,
        PaperPalette.green,
        PaperPalette.red,
        PaperPalette.yellow,
        PaperPalette.purple,
        PaperPalette.pink,
      ]) {
        expect(
          contrastBetween(colour, PaperPalette.paper),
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

    test('gives each mode its colour, on the dark and on the paper', () {
      expect(EditorMode.insert.colour, Palette.blue);
      expect(EditorMode.select.colour, Palette.yellow);
      expect(EditorMode.draw.colour, Palette.pink);
      expect(EditorMode.normal.colour, Palette.green);
      for (final mode in EditorMode.values) {
        expect(
          contrastBetween(mode.paperColour, PaperPalette.paper),
          greaterThanOrEqualTo(4.5),
          reason: mode.label,
        );
      }
    });

    test('sets the interface in the Sans, titles too', () {
      expect(Lettering.heading.fontFamily, Lettering.sans);
      expect(Lettering.heading.fontSize, Lettering.body);
      expect(Lettering.heading.fontWeight, FontWeight.w700);
      expect(Lettering.title.fontFamily, Lettering.sans);
      expect(Lettering.title.fontWeight, FontWeight.w600);
    });
  });

  group('What moves', () {
    Future<void> pumpRows(
      WidgetTester tester,
      List<String> names, {
      bool still = false,
    }) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Material(
            child: CursorList(
              itemCount: names.length,
              itemExtent: 20,
              cursor: 0,
              keys: names,
              itemBuilder: (context, index) => Text(names[index]),
            ),
          ),
        ),
      ),
    );
    double top(WidgetTester tester, String name) =>
        tester.getTopLeft(find.text(name)).dy;

    testWidgets('a row below one that opens goes to its place', (tester) async {
      await pumpRows(tester, <String>['a', 'b']);
      final before = top(tester, 'b');
      await pumpRows(tester, <String>['a', 'in a', 'also in a', 'b']);
      expect(top(tester, 'b'), before, reason: 'it starts where it was');
      await tester.pump(Motion.fold ~/ 4);
      expect(top(tester, 'b'), greaterThan(before));
      expect(top(tester, 'b'), lessThan(before + 40));
      // Shut again halfway, it goes back from where it is.
      final halfway = top(tester, 'b');
      await pumpRows(tester, <String>['a', 'b']);
      expect(top(tester, 'b'), closeTo(halfway, 0.5));
      await tester.pumpAndSettle();
      expect(top(tester, 'b'), before);
    });

    testWidgets('the row picked stays as bright under the pointer', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: CursorList(
              itemCount: 2,
              itemExtent: 20,
              cursor: 0,
              itemBuilder: (context, index) =>
                  Band(onTap: () {}, child: Text('$index')),
            ),
          ),
        ),
      );
      Color ground(int index) =>
          (tester
                      .widget<AnimatedContainer>(
                        find.ancestor(
                          of: find.text('$index'),
                          matching: find.byType(AnimatedContainer),
                        ),
                      )
                      .decoration!
                  as BoxDecoration)
              .color!;
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(pointer.removePointer);
      await pointer.addPointer(location: tester.getCenter(find.text('0')));
      await tester.pumpAndSettle();
      expect(ground(0).a, 0, reason: 'the band behind it shows');
      await pointer.moveTo(tester.getCenter(find.text('1')));
      await tester.pumpAndSettle();
      expect(ground(1), Palette.raised);
    });

    testWidgets('nothing, where the system asks for less of it', (
      tester,
    ) async {
      await pumpRows(tester, <String>['a', 'b'], still: true);
      final before = top(tester, 'b');
      await pumpRows(tester, <String>['a', 'in a', 'b'], still: true);
      expect(top(tester, 'b'), before + 20);
    });

    testWidgets('a place deeper slides in, one beside it comes up', (
      tester,
    ) async {
      Future<void> show(String place, int depth) => tester.pumpWidget(
        MaterialApp(
          home: Turning(
            place: place,
            depth: depth,
            child: Text(place, textDirection: TextDirection.ltr),
          ),
        ),
      );
      double left(String place) => tester.getTopLeft(find.text(place)).dx;
      await show('library', 0);
      await show('notebook', 1);
      await tester.pump(const Duration(milliseconds: 30));
      expect(left('notebook'), greaterThan(0), reason: 'on its way in');
      expect(left('library'), lessThan(0), reason: 'giving way');
      await tester.pumpAndSettle();
      expect(left('notebook'), 0);
      expect(find.text('library'), findsNothing);

      await show('library', 0);
      await tester.pump(const Duration(milliseconds: 30));
      expect(left('notebook'), greaterThan(0), reason: 'going the way it came');
      await tester.pumpAndSettle();
      await show('recent', 0);
      await tester.pump(const Duration(milliseconds: 30));
      expect(left('recent'), 0);
      await tester.pumpAndSettle();
      expect(find.text('library'), findsNothing);
    });
  });
}
