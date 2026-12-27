import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aantekening/src/chat/chat.dart';
import 'package:aantekening/src/chat/chat_pane.dart';
import 'package:aantekening/src/commands/app_command.dart';
import 'package:aantekening/src/commands/shortcuts.dart';
import 'package:aantekening/src/editor/printout_place.dart';
import 'package:aantekening/src/editor/sheet_choices.dart';
import 'package:aantekening/src/files/bin_view.dart';
import 'package:aantekening/src/layer/bar_choices.dart';
import 'package:aantekening/src/look/colour_picker.dart';
import 'package:aantekening/src/look/date_time_dialogs.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/reading/reading.dart';
import 'package:aantekening/src/reading/reading_shell.dart';
import 'package:aantekening/src/search/find_view.dart';
import 'package:aantekening/src/settings/settings_pane.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/library_menu.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'editor_harness.dart' show mockClipboard;
import 'fake_agent.dart';
import 'shell_harness.dart';

/// Pictures of the window, with each thing that floats over it open, in
/// the app's own typefaces, to be looked at: how it looks, not only that
/// it lays out.
///
///   AANTEKENING_SCREENS=1 flutter test test/screens_test.dart
///
/// writes them to `build/screens`, one PNG for each window and pane;
/// `AANTEKENING_SCREENS=picker` takes only the panes whose names hold it, or
/// with commas between them one of a few, and `AANTEKENING_SCREENS_SCALE=2` draws them twice as large, to see
/// whether things are centred and lined up.
void main() {
  final asks = Platform.environment['AANTEKENING_SCREENS']?.split(',');
  if (asks == null) {
    test('pictures of the window, when asked', () {}, skip: 'not asked');
    return;
  }
  bool asked(String name) =>
      asks.any((each) => each == '1' || name.contains(each));
  const windows = <String, Size>{
    'wide': Size(1500, 950),
    'phone': Size(420, 900),
  };
  final out = Directory(p.join('build', 'screens'))
    ..createSync(recursive: true);

  setUpAll(() async {
    await _loadTypefaces();
  });

  late AantekeningStore store;
  late Directory assets;
  setUp(() {
    assets = Directory.systemTemp.createTempSync('aantekening_screens_');
    _now = null;
    store = AantekeningStore.inMemory(
      assetDirectory: assets,
      clock: () => _now ?? DateTime.now(),
    );
  });
  tearDown(() async {
    await store.close();
    if (assets.existsSync()) assets.deleteSync(recursive: true);
  });

  // What the window says when the notes cannot be opened.
  for (final (name, error) in <(String, Object)>[
    ('notes-missing', const NotesFolderMissing('/media/usb/Notes')),
    ('notes-in-use', const NotesInUse()),
  ]) {
    if (!asked(name)) continue;
    testWidgets('wide $name', (tester) async {
      tester.view.physicalSize = windows['wide']!;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: windowKey,
          child: ProviderScope(
            overrides: [
              storeProvider.overrideWith((ref) => Future.error(error)),
              preferencesProvider.overrideWith(
                (ref) async => Preferences.inMemory(),
              ),
            ],
            retry: (_, _) => null,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.desk(),
              home: const HomeShell(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _picture(tester, p.join(out.path, 'wide $name.png'));
    }, variant: platformFor(windows['wide']!));
  }

  // A page of every kind of thing, to see each drawn.
  if (asked('wide a-rich-page')) {
    testWidgets('wide a-rich-page', (tester) async {
      await openLongLibrary(
        tester,
        store,
        windows['wide']!,
        contents: richPage,
      );
      await _picture(tester, p.join(out.path, 'wide a-rich-page.png'));
    }, variant: platformFor(windows['wide']!));
  }

  // The window for reading, as a phone shows it (ADR 79): what is pressed, one
  // after the other, to come to each part of it, by its name or its key's; and
  // on a small phone with large words, on its side and on a tablet.
  for (final (screen, window, scale) in <(String, Size, double)>[
    ('phone', const Size(438, 974), 1),
    ('small', const Size(330, 640), 1.5),
    ('side', const Size(892, 412), 1),
    ('tablet', const Size(1200, 800), 1),
  ]) {
    for (final MapEntry(key: name, value: pressed) in _read.entries) {
      final whole = 'reading $screen $name';
      if (!asked(whole)) continue;
      testWidgets(whole, (tester) async {
        tester.view.padding = const FakeViewPadding(top: 34, bottom: 22);
        await _openNotes(
          tester,
          store,
          window,
          reading: true,
          scale: scale,
          more: name == 'menu-full' ? 16 : 0,
        );
        for (final word in pressed) {
          final key = find.byKey(ValueKey<String>(word));
          await tester.tap(
            key.evaluate().isEmpty ? find.text(word).last : key.last,
          );
          await tester.pumpAndSettle();
        }
        if (_typed['find golf'] case final words? when name == 'search-words') {
          await tester.enterText(find.byType(EditableText), words);
          await tester.pumpAndSettle(const Duration(milliseconds: 250));
        }
        await _drawn(tester);
        await _picture(tester, p.join(out.path, '$whole.png'));
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    }
  }

  // What is opened from a menu or done on the page, one after the other.
  for (final MapEntry(key: name, value: act) in _acts.entries) {
    if (!asked(name)) continue;
    testWidgets('act $name', (tester) async {
      await openLongLibrary(
        tester,
        store,
        const Size(1100, 760),
        contents: richPage,
        agent: _talker,
      );
      await act(tester);
      await tester.pumpAndSettle();
      await _picture(tester, p.join(out.path, 'act $name.png'));
    }, variant: platformFor(const Size(1100, 760)));
  }

  // The layer that opens from Space, beside the bar at each side of the window.
  for (final (side, gives) in <(BarSide, PageGives)>[
    (BarSide.top, PageGives.moves),
    (BarSide.top, PageGives.stays),
    (BarSide.bottom, PageGives.stays),
    (BarSide.left, PageGives.moves),
    (BarSide.right, PageGives.stays),
  ]) {
    for (final MapEntry(key: place, value: keys) in _places.entries) {
      final name =
          'layer ${side.name}-${gives.name} ${place.replaceAll(' ', '-')}';
      if (!asked(name)) continue;
      testWidgets(name, (tester) async {
        const window = Size(1440, 860);
        await _openNotes(tester, store, window, side: side, gives: gives);
        for (final key in keys) {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
        }
        if (_typed[place] case final words?) {
          await tester.enterText(
            find.descendant(
              of: find.byType(FindView),
              matching: find.byType(TextField),
            ),
            words,
          );
          await tester.pump(FindView.typingPause);
        }
        await _drawn(tester);
        await _picture(tester, p.join(out.path, '$name.png'));
      }, variant: platformFor(const Size(1440, 860)));
    }
  }

  // With the keys named, and in a window with little room.
  for (final (kind, window, tips) in <(String, Size, bool)>[
    ('tips', const Size(1440, 860), true),
    ('small', const Size(820, 620), false),
  ]) {
    for (final side in <BarSide>[BarSide.top, BarSide.left]) {
      for (final place in <String>[
        'menu',
        'draw',
        'pen',
        'shapes',
        'text',
        'view',
        'graph',
        'settings within',
      ]) {
        final name = 'layer $kind ${side.name} $place';
        if (!asked(name)) continue;
        testWidgets(name, (tester) async {
          await _openNotes(tester, store, window, side: side);
          for (final key in _places[place]!) {
            await tester.sendKeyEvent(key);
            await tester.pumpAndSettle();
          }
          if (tips) {
            await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
            await tester.pumpAndSettle();
          }
          await _drawn(tester);
          await _picture(tester, p.join(out.path, '$name.png'));
        }, variant: platformFor(window));
      }
    }
  }

  for (final MapEntry(key: windowName, value: window) in windows.entries) {
    for (final MapEntry(key: pane, value: keys) in panes.entries) {
      if (!asked(pane)) continue;
      final name = '$windowName ${pane.replaceAll(' ', '-')}';
      testWidgets(name, (tester) async {
        await openLongLibrary(tester, store, window);
        await pressChord(tester, keys);
        await _picture(tester, p.join(out.path, '$name.png'));
      }, variant: platformFor(window));
    }
  }
}

/// What is pressed on the page to come to each place of the layer.
const Map<String, List<LogicalKeyboardKey>> _places =
    <String, List<LogicalKeyboardKey>>{
      'nothing': <LogicalKeyboardKey>[],
      'menu': <LogicalKeyboardKey>[LogicalKeyboardKey.space],
      'pages': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyP,
        LogicalKeyboardKey.keyJ,
      ],
      'draw': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyD,
      ],
      'colours': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.keyC,
      ],
      'marker': <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.keyH,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyD,
      ],
      'eraser': <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.keyE,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyD,
      ],
      'lasso': <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.keyL,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyD,
      ],
      'fill': <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.keyS,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.keyF,
        LogicalKeyboardKey.period,
        LogicalKeyboardKey.period,
        LogicalKeyboardKey.period,
      ],
      'text': <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyJ,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyF,
      ],
      'view': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyZ,
      ],
      'pen': <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.keyD,
      ],
      'shapes': <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.keyS,
      ],
      'ink picked by lasso': <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyV,
        LogicalKeyboardKey.keyA,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyD,
      ],
      'ink picked': <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyV,
        LogicalKeyboardKey.keyA,
        LogicalKeyboardKey.keyS,
      ],
      'recent': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyO,
      ],
      'calendar': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyO,
        LogicalKeyboardKey.tab,
      ],
      'history': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyO,
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.tab,
      ],
      'graph': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyG,
      ],
      'chat': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyC,
      ],
      'chat tab': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyW,
        LogicalKeyboardKey.keyC,
      ],
      'chat tab menu': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyW,
        LogicalKeyboardKey.keyC,
        LogicalKeyboardKey.escape,
        LogicalKeyboardKey.space,
      ],
      'empty tab': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyN,
        LogicalKeyboardKey.keyT,
      ],
      'graph gone': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyG,
        LogicalKeyboardKey.keyL,
        LogicalKeyboardKey.keyL,
        LogicalKeyboardKey.enter,
      ],
      'settings': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.comma,
      ],
      'settings within': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.comma,
        LogicalKeyboardKey.keyL,
        LogicalKeyboardKey.keyJ,
      ],
      'settings pen': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.comma,
        LogicalKeyboardKey.keyJ,
      ],
      'menu from the graph': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyG,
        LogicalKeyboardKey.space,
      ],
      'tabs': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyT,
        LogicalKeyboardKey.keyL,
      ],
      'bin': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyB,
      ],
      'sheets': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyS,
        LogicalKeyboardKey.keyL,
      ],
      'find empty': <LogicalKeyboardKey>[LogicalKeyboardKey.slash],
      'find golf': <LogicalKeyboardKey>[LogicalKeyboardKey.slash],
      'find nothing': <LogicalKeyboardKey>[LogicalKeyboardKey.slash],
      'find commands': <LogicalKeyboardKey>[LogicalKeyboardKey.slash],
      'insert': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyI,
      ],
    };

/// What is typed in the line of Find for a picture of what it finds.
const Map<String, String> _typed = <String, String>{
  'find golf': 'golf',
  'find nothing': 'zwaartekracht',
  'find commands': '>',
};

/// What time it is for what is written, where that is another than now.
DateTime? _now;

/// A page on [title] with a few lines of its own.
PageDocument _notePage(String id, String title, {int sheets = 0}) {
  final about = <String, List<String>>{
    'De slinger': <String>[
      'Kleine uitwijking',
      'De slinger is een golf in de tijd: hij keert terug.',
    ],
    'De golfvergelijking': <String>[
      'Een golf op een snaar',
      'Lopende golven, licht en geluid.',
    ],
    'Interferentie': <String>[
      'Twee spleten',
      'Het verschil in weg is een heel aantal golflengten.',
    ],
    'Zuurdesem': <String>[
      'Schema',
      '2000 gram deeg, 70 % water, een nacht in de koelkast.',
    ],
    'Focaccia': <String>[
      'Voor vier',
      'Een golf olijfolie eroverheen, dan 20 minuten op 220 graden.',
    ],
  }[title];
  final page = richPage(id);
  return PageDocument(
    id: id,
    canvas: sheets == 0
        ? page.canvas
        : CanvasSettings(
            layout: NoteLayout.pages,
            sheets: Sheets(
              templates: <SheetTemplate>[
                for (var i = 0; i < sheets; i++) SheetTemplate.values[i % 4],
              ],
              orientations: <SheetOrientation>[
                for (var i = 0; i < sheets; i++)
                  i == 3
                      ? SheetOrientation.landscape
                      : SheetOrientation.portrait,
              ],
            ),
          ),
    elements: <NoteElement>[
      if (about == null)
        ...page.elements
      else ...<NoteElement>[
        TextElement(
          id: 'text',
          frame: const Frame(x: 40, y: 110, width: 560, height: 160),
          createdAt: 0,
          updatedAt: 0,
          blocks: <TextBlock>[
            TextBlock(
              kind: TextBlockKind.heading1,
              runs: <TextRun>[TextRun(about[0])],
            ),
            TextBlock.plain(about[1]),
          ],
        ),
        ...page.elements.skip(1),
      ],
    ],
  );
}

/// What is pressed on the phone to come to each part of its window.
const Map<String, List<String>> _read = <String, List<String>>{
  'page': <String>[],
  'menu': <String>['Notes'],
  'menu-full': <String>['Notes'],
  'notebook': <String>['Notes', 'Theoretische natuurkunde'],
  'recent': <String>['Notes', 'Recent'],
  'search': <String>['Search'],
  'search-words': <String>['Search'],
  'contents': <String>['Contents'],
};

/// The window on a few notebooks of pages, with three tabs.
Future<void> _openNotes(
  WidgetTester tester,
  AantekeningStore store,
  Size window, {
  BarSide side = BarSide.top,
  PageGives gives = PageGives.moves,
  bool reading = false,
  double scale = 1,
  int more = 0,
}) async {
  const notes = <String, Map<String, List<String>>>{
    'Theoretische natuurkunde': <String, List<String>>{
      'Klassieke mechanica': <String>[
        'De wetten van Newton',
        'Behoudswetten',
        'De slinger',
        'Lagrange',
      ],
      'Golven': <String>['De golfvergelijking', 'Interferentie', 'Doppler'],
      'Kwantummechanica': <String>['Dubbele spleet'],
    },
    'Wiskunde': <String, List<String>>{
      'Analyse': <String>['Reeksen', 'Fourier'],
    },
    'Keuken': <String, List<String>>{
      'Brood': <String>['Zuurdesem', 'Focaccia'],
    },
  };
  // Written over the last days, the first pages last.
  final today = DateTime.now();
  var ago = 0;
  final ids = <String, (String, String, String)>{};
  for (final MapEntry(key: title, value: sections) in notes.entries) {
    final notebook = await store.library.createNotebook(title: title);
    for (final MapEntry(key: name, value: pages) in sections.entries) {
      final section = await store.library.createSection(
        notebookId: notebook.id,
        title: name,
      );
      for (final page in pages) {
        _now = DateTime(
          today.year,
          today.month,
          today.day - const <int>[0, 0, 0, 1, 1, 3, 4, 9][ago % 8],
          0,
          1 + ago * 7 % 50,
        );
        ago++;
        final made = await store.pages.createPage(
          sectionId: section.id,
          title: page,
        );
        await store.pages.saveDocument(
          made.id,
          _notePage(made.id, page, sheets: page == 'De slinger' ? 5 : 0),
        );
        ids[page] = (notebook.id, section.id, made.id);
      }
    }
  }
  _now = null;
  for (var i = 0; i < more; i++) {
    await store.library.createNotebook(title: 'Schrift ${i + 1}');
  }
  await store.pages.deletePage(ids['Doppler']!.$3);
  await store.pages.deletePage(ids['Reeksen']!.$3);
  Map<String, Object?> tab(String page) {
    final (notebook, section, id) = ids[page]!;
    return <String, Object?>{
      'notebook': notebook,
      'section': section,
      'page': id,
    };
  }

  final (_, _, open) = ids['De slinger']!;
  await store.tags.setTags(open, <String>['mechanica', 'tentamen']);
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(
    RepaintBoundary(
      key: windowKey,
      child: ProviderScope(
        overrides: [
          storeProvider.overrideWith((ref) async => store),
          readingProvider.overrideWithValue(reading),
          preferencesProvider.overrideWith(
            (ref) async => Preferences.inMemory(<String, Object?>{
              'tabs': <Object?>[
                tab('De slinger'),
                tab('De golfvergelijking'),
                tab('Zuurdesem'),
              ],
              'recent.pages': <String>[
                open,
                ids['De golfvergelijking']!.$3,
                ids['Zuurdesem']!.$3,
                ids['Fourier']!.$3,
              ],
              'bar.side': side.name,
              'layer.page': gives.name,
            }),
          ),
          agentLauncherProvider.overrideWithValue(FakeAgents().launcher),
        ],
        child: ShellApp(
          home: reading ? const ReadingShell() : const HomeShell(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Waits for the pages to have been drawn small, which takes real time.
Future<void> _drawn(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pumpAndSettle();
  }
}

BuildContext _window(WidgetTester tester) =>
    tester.element(find.byType(HomeShell));

void _run(WidgetTester tester, AppCommand command) =>
    ProviderScope.containerOf(_window(tester))
        .read(commandHandlersProvider)
        .run(command);

void _settings(WidgetTester tester, SettingsPage page) {
  final container = ProviderScope.containerOf(_window(tester));
  container.read(settingsShownProvider.notifier).show(page);
  container.read(tabsProvider.notifier).showPane(SidePane.settings);
}

/// Each thing done in the window for a picture of it.
final Map<String, Future<void> Function(WidgetTester)> _acts =
    <String, Future<void> Function(WidgetTester)>{
      for (final page in SettingsPage.values)
        'settings-${page.name}': (tester) async => _settings(tester, page),
      'tags': (tester) async => _run(tester, AppCommand.pageTags),
      'latex': (tester) async => _run(tester, AppCommand.insertLatex),
      'bin': (tester) async => _run(tester, AppCommand.bin),
      'plotter': (tester) async => _run(tester, AppCommand.plotter),
      'pdf': (tester) async {
        await tester.runAsync(() async {
          _run(tester, AppCommand.savePdf);
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
      },
      'name': (tester) async => unawaited(
        promptForName(
          _window(tester),
          title: 'Rename the section',
          hint: 'Its name',
          initial: 'Golven',
        ),
      ),
      'purge': (tester) async =>
          unawaited(confirmPurge(_window(tester), '“Golven”')),
      'date': (tester) async =>
          unawaited(askForDate(_window(tester), DateTime(2026, 12, 9))),
      'time': (tester) async => unawaited(
        askForTime(_window(tester), const TimeOfDay(hour: 14, minute: 30)),
      ),
      'colour': (tester) async => unawaited(
        showColorPicker(
          _window(tester),
          title: 'Text colour',
          initial: 0xFF2F62CF,
        ),
      ),
      'sheet': (tester) async => unawaited(
        chooseSheet(
          _window(tester),
          title: 'Paper',
          selected: SheetTemplate.blank,
          size: SheetSize.a4,
        ),
      ),
      'printout': (tester) async => unawaited(
        choosePrintoutPlace(
          _window(tester),
          pages: 12,
          places: PrintoutPlace.values,
        ),
      ),
      // In a text box: the caret, then text selected, then a formula.
      'box': (tester) async => tester.tapAt(const Offset(150, 290)),
      'box-selected': (tester) async {
        await tester.tapAt(const Offset(150, 290));
        await tester.pumpAndSettle();
        await pressChord(tester, <LogicalKeyboardKey>[
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.keyA,
        ]);
      },
      'box-menu': (tester) async {
        await tester.tapAt(const Offset(150, 290));
        await tester.pumpAndSettle();
        mockClipboard(tester);
        // The spelling of the word at the caret is looked up in real time.
        await tester.runAsync(() async {
          _run(tester, AppCommand.pickedMenu);
          await Future<void>.delayed(const Duration(milliseconds: 500));
        });
      },
      'formula': (tester) async => tester.tapAt(const Offset(200, 200)),
      'picked': (tester) async => tester.tapAt(const Offset(700, 420)),
      // A drop-down open, of a few and of many.
      'drop-down': (tester) async {
        _settings(tester, SettingsPage.pen);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Eraser').first);
      },
      'drop-down-many': (tester) async {
        _run(tester, AppCommand.chat);
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('A model with a very'));
      },
      'pen': (tester) async => _run(tester, AppCommand.pen),
      'search': (tester) async {
        _run(tester, AppCommand.search);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(FindView),
            matching: find.byType(TextField),
          ),
          'golven',
        );
        await tester.pump(FindView.typingPause);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
      },
      'chat-talk': (tester) async {
        _run(tester, AppCommand.chat);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(ChatPane),
            matching: find.byType(TextField),
          ),
          'Klopt de golfvergelijking zo?',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      },
      // One chat asks something, another is in its place.
      'chats-several': (tester) async => _severalChats(tester),
      'chats-several-menu': (tester) async {
        await _severalChats(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
      },
      'chats-several-list': (tester) async {
        await _severalChats(tester);
        await tester.tap(find.text('Chats'));
      },
    };

/// A chat that asks something, and another begun in its place.
Future<void> _severalChats(WidgetTester tester) async {
  _run(tester, AppCommand.chat);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(
      of: find.byType(ChatPane),
      matching: find.byType(TextField),
    ),
    'Klopt de golfvergelijking zo?',
  );
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
  _run(tester, AppCommand.newChat);
  await tester.pumpAndSettle();
}

/// An agent with something of everything to say.
FakeAgent _talker(AgentKind kind) => FakeAgent(
  kind: kind,
  options: const <AgentOption>[
    longModels,
    AgentOption(
      id: 'mode',
      name: 'Mode',
      value: 'ask',
      choices: <({String value, String name})>[
        (value: 'ask', name: 'Ask first'),
        (value: 'go', name: 'Go ahead'),
      ],
    ),
  ],
  turn: (agent, text, context) async => agent
    ..tell(const AgentThought('Eerst de pagina lezen, dan narekenen.'))
    ..tell(
      const AgentTool(
        ToolCall(
          id: 's',
          title: 'mcp__aantekening__search_notes',
          kind: ToolKind.search,
          status: ToolStatus.done,
        ),
      ),
    )
    ..tell(
      const AgentText(
        r'Ja, **bijna**: de fase hoort $kx - \omega t$ te zijn.'
        '\n\n- lopend naar rechts\n- met snelheid `omega / k`\n',
      ),
    )
    ..tell(
      const AgentAsks(
        PermissionRequest(
          id: 'p',
          tool: ToolCall(
            id: 'e',
            title: 'edit_page',
            kind: ToolKind.edit,
            detail: 'Een pagina met een titel',
          ),
          choices: <PermissionChoice>[
            PermissionChoice(
              id: 'y',
              label: 'Allow once',
              kind: PermissionKind.allowOnce,
            ),
            PermissionChoice(
              id: 'n',
              label: 'Not now',
              kind: PermissionKind.rejectOnce,
            ),
          ],
        ),
      ),
    ),
);

/// Writes a picture of the window to [path].
Future<void> _picture(WidgetTester tester, String path) async {
  // Shadows as they are, soft: tests draw them as solid boxes otherwise.
  debugDisableShadows = false;
  for (final element in find.byType(RepaintBoundary).evaluate()) {
    element.renderObject!.markNeedsPaint();
  }
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(windowKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio:
          double.tryParse(
            Platform.environment['AANTEKENING_SCREENS_SCALE'] ?? '',
          ) ??
          1,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path).writeAsBytesSync(png!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

/// The app's typefaces, read from its fonts folder: tests otherwise draw
/// every letter as a box.
Future<void> _loadTypefaces() async {
  final families = <String, List<String>>{};
  for (final file in Directory('fonts').listSync()) {
    final name = p.basename(file.path);
    if (!name.endsWith('.ttf') && !name.endsWith('.otf')) continue;
    final family = switch (name) {
      _ when name.startsWith('SourceSans3') => 'Source Sans 3',
      _ when name.startsWith('SourceCodePro') => 'Source Code Pro',
      _ when name.startsWith('LibertinusSerif') => 'Libertinus Serif',
      _ when name.startsWith('LibertinusSans') => 'Libertinus Sans',
      _ when name.startsWith('IBMPlexSans') => 'IBM Plex Sans',
      _ when name.startsWith('IBMPlexMono') => 'IBM Plex Mono',
      _ when name.startsWith('Carlito') => 'Carlito',
      _ when name.startsWith('Inconsolata') => 'Inconsolata Aantekening',
      _ => null,
    };
    if (family != null) (families[family] ??= <String>[]).add(file.path);
  }
  for (final MapEntry(key: family, value: files) in families.entries) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(
        Future<ByteData>.value(
          ByteData.sublistView(File(file).readAsBytesSync()),
        ),
      );
    }
    await loader.load();
  }
}
