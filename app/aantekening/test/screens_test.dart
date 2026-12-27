import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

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
import 'package:aantekening/src/search/search_line.dart';
import 'package:aantekening/src/settings/settings_view.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/library_menu.dart';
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
/// `AANTEKENING_SCREENS=picker` takes only the panes whose names hold it,
/// and `AANTEKENING_SCREENS_SCALE=2` draws them twice as large, to see
/// whether things are centred and lined up.
void main() {
  final asked = Platform.environment['AANTEKENING_SCREENS'];
  if (asked == null) {
    test('pictures of the window, when asked', () {}, skip: 'not asked');
    return;
  }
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
    store = AantekeningStore.inMemory(assetDirectory: assets);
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
    if (asked != '1' && !name.contains(asked)) continue;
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
  if (asked == '1' || 'wide a-rich-page'.contains(asked)) {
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

  // The window for reading, as a phone shows it (ADR 65): what is pressed
  // along its foot, one after the other, to come to each part of it.
  for (final (name, pressed) in <(String, List<String>)>[
    ('a-page', <String>[]),
    ('contents', <String>['Contents']),
    ('notebook', <String>['Library']),
    ('shelf', <String>['Library', 'Library']),
    ('recent', <String>['Recent']),
    ('search', <String>['Search']),
  ]) {
    final whole = 'reading $name';
    if (asked != '1' && !whole.contains(asked)) continue;
    testWidgets(whole, (tester) async {
      await openLongLibrary(
        tester,
        store,
        const Size(412, 892),
        contents: richPage,
        reading: true,
      );
      for (final word in pressed) {
        await tester.tap(find.text(word).first);
        await tester.pumpAndSettle();
        // Its section unfolded.
        final section = find.textContaining('Klassieke');
        if (word == 'Library' && section.evaluate().isNotEmpty) {
          await tester.tap(section.first);
          await tester.pumpAndSettle();
        }
      }
      await _picture(tester, p.join(out.path, '$whole.png'));
    }, variant: platformFor(const Size(412, 892)));
  }

  // What is opened from a menu or done on the page, one after the other.
  for (final MapEntry(key: name, value: act) in _acts.entries) {
    if (asked != '1' && !name.contains(asked)) continue;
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
      if (asked != '1' && !name.contains(asked)) continue;
      testWidgets(name, (tester) async {
        const window = Size(1440, 860);
        await _openNotes(tester, store, window, side: side, gives: gives);
        for (final key in keys) {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
        }
        await _drawn(tester);
        await _picture(tester, p.join(out.path, '$name.png'));
      }, variant: platformFor(const Size(1440, 860)));
    }
  }

  // With the keys named, and in a window with little room.
  for (final (name, window, side, tips) in <(String, Size, BarSide, bool)>[
    ('layer tips top', const Size(1440, 860), BarSide.top, true),
    ('layer tips left', const Size(1440, 860), BarSide.left, true),
    ('layer small top', const Size(820, 620), BarSide.top, false),
    ('layer small left', const Size(820, 620), BarSide.left, false),
  ]) {
    if (asked != '1' && !name.contains(asked)) continue;
    testWidgets(name, (tester) async {
      await _openNotes(
        tester,
        store,
        window,
        side: side,
        gives: PageGives.moves,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      if (tips) {
        await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
        await tester.pumpAndSettle();
      }
      await _drawn(tester);
      await _picture(tester, p.join(out.path, '$name.png'));
    }, variant: platformFor(window));
  }

  for (final MapEntry(key: windowName, value: window) in windows.entries) {
    for (final MapEntry(key: pane, value: keys) in panes.entries) {
      if (asked != '1' && !pane.contains(asked)) continue;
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
      'insert': <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyI,
      ],
    };

/// The window on a few notebooks of pages, with three tabs.
Future<void> _openNotes(
  WidgetTester tester,
  AantekeningStore store,
  Size window, {
  required BarSide side,
  required PageGives gives,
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
  final ids = <String, (String, String, String)>{};
  for (final MapEntry(key: title, value: sections) in notes.entries) {
    final notebook = await store.library.createNotebook(title: title);
    for (final MapEntry(key: name, value: pages) in sections.entries) {
      final section = await store.library.createSection(
        notebookId: notebook.id,
        title: name,
      );
      for (final page in pages) {
        final made = await store.pages.createPage(
          sectionId: section.id,
          title: page,
        );
        await store.pages.saveDocument(made.id, richPage(made.id));
        ids[page] = (notebook.id, section.id, made.id);
      }
    }
  }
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
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: windowKey,
      child: ProviderScope(
        overrides: [
          storeProvider.overrideWith((ref) async => store),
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
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.desk(),
          home: const HomeShell(),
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

/// Each thing done in the window for a picture of it.
final Map<String, Future<void> Function(WidgetTester)> _acts =
    <String, Future<void> Function(WidgetTester)>{
      for (final page in SettingsPage.values)
        'settings-${page.name}': (tester) async =>
            unawaited(showSettings(_window(tester), page: page)),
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
        unawaited(showSettings(_window(tester), page: SettingsPage.pen));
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
            of: find.byType(SearchLine),
            matching: find.byType(TextField),
          ),
          'golven',
        );
        await tester.pump(SearchLine.typingPause);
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
    };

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
