/// Four made-up pages, each written on another day, for the tests of what goes
/// from page to page: the views of the layer, the graph.
library;

import 'dart:io';

import 'package:aantekening/src/chat/chat.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_agent.dart';
import 'shell_harness.dart' show ShellApp;

/// Light, Mirrors and Lenses in the section Optics of the notebook Physics, and
/// Sourdough in the section Bread of the notebook Kitchen.
class SmallLibrary {
  SmallLibrary._(this._assets) {
    store = AantekeningStore.inMemory(
      assetDirectory: _assets,
      clock: () => _written,
    );
  }

  static Future<SmallLibrary> made() async {
    final library = SmallLibrary._(
      Directory.systemTemp.createTempSync('aantekening_small_'),
    );
    await library._fill();
    return library;
  }

  final Directory _assets;
  late final AantekeningStore store;
  DateTime _written = DateTime.now();

  /// The pages by their titles, the sections by theirs, and the settings, which
  /// the tabs are among.
  final Map<String, PageRef> pages = <String, PageRef>{};
  final Map<String, Section> sections = <String, Section>{};
  late Preferences preferences;

  Future<void> _fill() async {
    final now = DateTime.now();
    var minute = 0;
    // Each title, the days ago it was written, and what is on it.
    for (final (section, title, ago, text) in <(String, String, int, String)>[
      ('Optics', 'Light', 40, 'waves and rays'),
      ('Optics', 'Mirrors', 1, 'the angle of incidence'),
      ('Optics', 'Lenses', 0, 'the angle through a lens'),
      ('Bread', 'Sourdough', 0, 'flour and water'),
    ]) {
      _written = DateTime(now.year, now.month, now.day - ago, 0, ++minute);
      final within = sections[section] ??= await () async {
        final notebook = await store.library.createNotebook(
          title: section == 'Bread' ? 'Kitchen' : 'Physics',
        );
        return store.library.createSection(
          notebookId: notebook.id,
          title: section,
        );
      }();
      final page = await store.pages.createPage(
        sectionId: within.id,
        title: title,
      );
      await store.pages.saveDocument(
        page.id,
        PageDocument.empty(id: page.id).withElementAdded(
          TextElement(
            id: 'text',
            frame: const Frame(x: 40, y: 200, width: 300, height: 40),
            createdAt: 0,
            updatedAt: 0,
            blocks: <TextBlock>[TextBlock.plain(text)],
          ),
        ),
      );
      pages[title] = page;
    }
    _written = now;
  }

  Future<void> gone() async {
    await store.close();
    if (_assets.existsSync()) _assets.deleteSync(recursive: true);
  }

  /// A tab on the page called [title], as it is kept.
  Map<String, Object?> tabOn(String title) {
    final section = sections.values.firstWhere(
      (section) => section.id == pages[title]!.sectionId,
    );
    return <String, Object?>{
      'notebook': section.notebookId,
      'section': section.id,
      'page': pages[title]!.id,
    };
  }

  /// The window, a tab on each of [tabs], the first showing.
  Future<ProviderContainer> open(
    WidgetTester tester, {
    List<String> tabs = const <String>['Light'],
    Map<String, Object?> settings = const <String, Object?>{},
    Size window = const Size(1440, 860),
  }) async {
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    preferences = Preferences.inMemory(<String, Object?>{
      'tabs': <Object?>[for (final title in tabs) tabOn(title)],
      ...settings,
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeProvider.overrideWith((ref) async => store),
          preferencesProvider.overrideWith((ref) async => preferences),
          agentLauncherProvider.overrideWithValue(FakeAgents().launcher),
        ],
        child: const ShellApp(home: HomeShell()),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(HomeShell)));
  }

  /// The title of the page showing, or nothing for none of these.
  String showing(ProviderContainer container) =>
      pages.entries
          .where(
            (page) => page.value.id == container.read(selectedPageProvider),
          )
          .firstOrNull
          ?.key ??
      '';
}
