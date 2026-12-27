/// That nothing flashes black: neither from note to note, nor in the settings.
library;

import 'dart:math' as math;

import 'package:aantekening/src/editor/page_editor.dart';
import 'package:aantekening/src/editor/page_title.dart';
import 'package:aantekening/src/look/controls.dart';
import 'package:aantekening/src/look/palette.dart';
import 'package:aantekening/src/settings/settings_pane.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'small_library.dart';

/// Nothing in a window goes dark on the way from one look to the next: looked
/// at frame by frame, as the eye catches what a settled window no longer shows.
void main() {
  late SmallLibrary library;
  setUp(() async => library = await SmallLibrary.made());
  tearDown(() => library.gone());

  /// The darkest there is in [area] just now, 0 for black.
  Future<int> darkest(WidgetTester tester, Rect area) async {
    final layer =
        RendererBinding.instance.renderViews.first.debugLayer! as OffsetLayer;
    return (await tester.runAsync(() async {
      final image = await layer.toImage(area);
      final bytes = (await image.toByteData())!;
      image.dispose();
      var least = 255;
      for (var at = 0; at < bytes.lengthInBytes; at += 4) {
        final Uint8List pixel = bytes.buffer.asUint8List(at, 3);
        final most = pixel.reduce((a, b) => a > b ? a : b);
        if (most < least) least = most;
      }
      return least;
    }))!;
  }

  /// No darker than what lies round the panes, but for the rounding of a blend.
  final ground = (Palette.side.r * 255).round() - 4;

  testWidgets('clicking from page to page and row to row in the settings', (
    tester,
  ) async {
    final container = await library.open(tester);
    container.read(tabsProvider.notifier).showPane(SidePane.settings);
    await tester.pumpAndSettle();
    final pane = tester.getRect(find.byType(SettingsPane)).deflate(14);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: pane.center);

    Future<void> click(Finder on) async {
      await mouse.moveTo(tester.getCenter(on));
      // The pointer is on it for a moment, as it always is.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await mouse.down(tester.getCenter(on));
      await tester.pump();
      await mouse.up();
      for (var frame = 0; frame < 16; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          await darkest(tester, pane),
          greaterThanOrEqualTo(ground),
          reason: '$on, ${frame * 16} ms after the click',
        );
      }
    }

    Finder inSettings(String words) => find.descendant(
      of: find.byType(SettingsPane),
      matching: find.text(words),
    );
    await click(inSettings('Pen').first);
    await click(inSettings('Files').first);
    await click(inSettings('Appearance').first);
    await click(find.byType(SwitchKnob).first);
    await click(inSettings('Always'));
    await click(inSettings('With ?'));
  });

  testWidgets('the pages do not say there is nothing before they are read', (
    tester,
  ) async {
    await library.open(tester);
    for (final key in <LogicalKeyboardKey>[
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.keyP,
      LogicalKeyboardKey.keyH,
      LogicalKeyboardKey.keyH,
      LogicalKeyboardKey.keyJ,
      LogicalKeyboardKey.keyK,
    ]) {
      await tester.sendKeyEvent(key);
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          find.textContaining(' yet: n makes one'),
          findsNothing,
          reason: '${key.debugName}, frame $frame',
        );
      }
      await tester.pumpAndSettle();
    }
    expect(find.text('Kitchen'), findsWidgets);
  });

  group('from page to page', () {
    /// Puts so much on the page [title], far beneath what is in view, that it
    /// is read beside the window and is there only some frames later.
    Future<void> fill(String title) async {
      final some = math.Random(1);
      final page = library.pages[title]!;
      final document = (await library.store.pages.loadDocument(page.id))!;
      await library.store.pages.saveDocument(
        page.id,
        document.withElementAdded(
          TextElement(
            id: 'much',
            frame: const Frame(x: 40, y: 9000, width: 300, height: 40),
            createdAt: 0,
            updatedAt: 0,
            blocks: <TextBlock>[
              TextBlock.plain(
                String.fromCharCodes(<int>[
                  for (var at = 0; at < 70000; at++) 33 + some.nextInt(90),
                ]),
              ),
            ],
          ),
        ),
      );
    }

    /// What was read beside the window has come.
    Future<void> read(WidgetTester tester) => tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );

    /// Paper with nothing on it, whichever page is open.
    Rect blank(WidgetTester tester) {
      final page = tester.getRect(find.byType(PageEditor));
      return Rect.fromLTRB(
        page.left + 600,
        page.top + 320,
        page.right - 60,
        page.bottom - 60,
      );
    }

    String title(WidgetTester tester) => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byType(PageTitle),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;
    Finder words(String words) => find.descendant(
      of: find.byType(PageEditor),
      matching: find.textContaining(words, findRichText: true),
    );

    testWidgets('the one before stays until the next is there, whole', (
      tester,
    ) async {
      await fill('Mirrors');
      await fill('Lenses');
      await library.store.tags.setTags(library.pages['Mirrors']!.id, <String>[
        'glass',
      ]);
      final container = await library.open(
        tester,
        tabs: <String>['Light', 'Mirrors', 'Lenses'],
      );
      const before = <String, String>{
        'Light': 'waves and rays',
        'Mirrors': 'the angle of incidence',
        'Lenses': 'the angle through a lens',
      };
      final tabs = container.read(tabsProvider.notifier);
      for (final (at, from, to) in <(int, String, String)>[
        (1, 'Light', 'Mirrors'),
        (2, 'Mirrors', 'Lenses'),
        (1, 'Lenses', 'Mirrors'),
      ]) {
        tabs.activate(at);
        for (var frame = 0; frame < 8; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(words(before[from]!), findsOneWidget);
          expect(title(tester), from);
        }
        // Looking at what is painted lets what is read come in.
        for (var frame = 0; frame < 30; frame++) {
          expect(await darkest(tester, blank(tester)), 255, reason: to);
          final shown = words(before[to]!).evaluate().isEmpty ? from : to;
          expect(words(before[shown]!), findsOneWidget);
          expect(title(tester), shown);
          expect(
            find.text('#glass'),
            shown == 'Mirrors' ? findsOneWidget : findsNothing,
          );
          await tester.pump(const Duration(milliseconds: 16));
        }
        await read(tester);
        await tester.pump();
        expect(words(before[to]!), findsOneWidget);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('one not there yet takes no keys and no clicks for the one '
        'still in view, and has them once it is', (tester) async {
      await fill('Mirrors');
      final container = await library.open(
        tester,
        tabs: <String>['Light', 'Mirrors'],
      );
      await tester.tap(find.byType(PageTitle));
      await tester.pump();
      container.read(tabsProvider.notifier).activate(1);
      await tester.pump();
      expect(title(tester), 'Light');
      final editable = tester.widget<EditableText>(
        find.descendant(
          of: find.byType(PageTitle),
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.focusNode.hasFocus, isFalse);
      await tester.tapAt(tester.getCenter(find.byType(PageTitle)));
      await tester.pump();
      expect(editable.focusNode.hasFocus, isFalse);
      await tester.tapAt(blank(tester).center);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
      await tester.pump();

      await read(tester);
      await tester.pumpAndSettle();
      expect(title(tester), 'Mirrors');
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Canvas');
      expect(
        (await library.store.pages.findPage(library.pages['Light']!.id))!.title,
        'Light',
      );
      final left = await library.store.pages.loadDocument(
        library.pages['Light']!.id,
      );
      expect(left!.elements, hasLength(1));
    });

    testWidgets('one that takes long says so', (tester) async {
      await fill('Mirrors');
      final container = await library.open(
        tester,
        tabs: <String>['Light', 'Mirrors'],
      );
      container.read(tabsProvider.notifier).activate(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('opening …'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('opening …'), findsOneWidget);
      await read(tester);
      await tester.pumpAndSettle();
      expect(find.text('opening …'), findsNothing);
      expect(title(tester), 'Mirrors');
    });

    testWidgets('one opened where none was is white from the start', (
      tester,
    ) async {
      await fill('Mirrors');
      final container = await library.open(
        tester,
        tabs: <String>['Light', 'Mirrors'],
      );
      final tabs = container.read(tabsProvider.notifier);
      tabs.turnPane(SidePane.settings);
      await tester.pumpAndSettle();
      expect(find.byType(PageEditor), findsNothing);
      tabs.activate(container.read(tabsProvider).tabs.length - 1);
      await tester.pump();
      expect(await darkest(tester, blank(tester)), 255);
      await read(tester);
      await tester.pumpAndSettle();
      expect(title(tester), 'Mirrors');
    });
  });
}
