import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/shell/list_order.dart';
import 'package:aantekening/src/shell/picker.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart'
    show inPanes, shellWith, showPanes, useSurface, wideWindow;

PageRef _page(String title, {int created = 0, int changed = 0}) => PageRef(
  id: title,
  sectionId: 'section',
  title: title,
  position: 0,
  createdAt: created,
  updatedAt: changed,
);

/// The titles among [titles] in the order they are shown, top to bottom.
List<String> _shown(WidgetTester tester, List<String> titles) =>
    <String>[...titles]..sort(
      (a, b) => tester
          .getTopLeft(inPanes(find.text(a)))
          .dy
          .compareTo(tester.getTopLeft(inPanes(find.text(b))).dy),
    );

void main() {
  group('names', () {
    test('compare as a person reads them', () {
      final names = <String>[
        '10.1 Optik',
        'übung',
        '5.3 Stehende Wellen',
        'Zusammenfassung',
        'Aufgaben',
        '5.10 Interferenz',
      ]..sort(compareNames);
      expect(names, <String>[
        '5.3 Stehende Wellen',
        '5.10 Interferenz',
        '10.1 Optik',
        'Aufgaben',
        'übung',
        'Zusammenfassung',
      ]);
    });

    test(
      'compare numbers by their value, however long, zeros before or not',
      () {
        final names = <String>[
          '12345678901234567891 Laatste',
          '010 Tiende',
          '9 Negende',
          '12345678901234567890 Voorlaatste',
          '07 b',
          '2 Tweede',
          '7 a',
        ]..sort(compareNames);
        expect(names, <String>[
          '2 Tweede',
          '7 a',
          '07 b',
          '9 Negende',
          '010 Tiende',
          '12345678901234567890 Voorlaatste',
          '12345678901234567891 Laatste',
        ]);
      },
    );
  });

  group('orders', () {
    final pages = <PageRef>[
      _page('B', created: 2, changed: 30),
      _page('C', created: 3, changed: 10),
      _page('A', created: 1, changed: 20),
    ];
    List<String> titles(ListOrder order) => <String>[
      for (final page in order.sort(pages)) page.title,
    ];

    test('each way round', () {
      expect(titles(ListOrder.arranged), <String>['B', 'C', 'A']);
      expect(titles(ListOrder.createdNewest), <String>['C', 'B', 'A']);
      expect(titles(ListOrder.createdOldest), <String>['A', 'B', 'C']);
      expect(titles(ListOrder.changedNewest), <String>['B', 'A', 'C']);
      expect(titles(ListOrder.changedOldest), <String>['C', 'A', 'B']);
      expect(titles(ListOrder.nameAscending), <String>['A', 'B', 'C']);
      expect(titles(ListOrder.nameDescending), <String>['C', 'B', 'A']);
    });

    test('ties keep the order they were arranged in', () {
      final same = <PageRef>[_page('B'), _page('A'), _page('C')];
      expect(
        ListOrder.createdNewest.sort(same).map((page) => page.title),
        <String>['B', 'A', 'C'],
      );
    });
  });

  group('the panes', () {
    late AantekeningStore store;
    late String sectionId;
    const titles = <String>['Beta', 'Alpha', 'Gamma'];

    setUp(() async {
      store = AantekeningStore.inMemory();
      final notebook = await store.library.createNotebook(title: 'Physik');
      sectionId = (await store.library.createSection(
        notebookId: notebook.id,
        title: 'Wellen',
      )).id;
      for (final title in titles) {
        await store.pages.createPage(sectionId: sectionId, title: title);
      }
    });

    tearDown(() => store.close());

    Future<void> openSection(
      WidgetTester tester,
      Preferences preferences,
    ) async {
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store, preferences: preferences));
      await tester.pumpAndSettle();
      await showPanes(tester);
      await tester.tap(inPanes(find.text('Physik')));
      await tester.pumpAndSettle();
      await tester.tap(inPanes(find.text('Wellen')));
      await tester.pumpAndSettle();
    }

    Future<List<String>> stored() async => <String>[
      for (final page in await store.pages.listPages(sectionId)) page.title,
    ];

    testWidgets('sort the pages by name, and back as arranged', (tester) async {
      final preferences = Preferences.inMemory();
      await openSection(tester, preferences);
      expect(_shown(tester, titles), titles);

      // Over to the pages, to order them with O.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pumpAndSettle();
      Future<void> choose(String order) async {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyO, character: 'O');
        await tester.pumpAndSettle();
        await tester.tap(find.text(order).last);
        await tester.pumpAndSettle();
      }

      await choose('Name, Z to A');
      expect(_shown(tester, titles), <String>['Gamma', 'Beta', 'Alpha']);
      expect(preferences['library.order.pages'], 'nameDescending');
      await choose('Name, A to Z');
      expect(_shown(tester, titles), <String>['Alpha', 'Beta', 'Gamma']);
      await choose('As arranged');
      expect(_shown(tester, titles), titles);
    });

    testWidgets('drag a page above another to arrange them', (tester) async {
      await openSection(tester, Preferences.inMemory());

      final from = tester.getCenter(inPanes(find.text('Gamma')));
      final to =
          tester.getTopLeft(inPanes(find.text('Beta'))) + const Offset(10, 1);
      await tester.dragFrom(from, to - from, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();

      expect(await stored(), <String>['Gamma', 'Beta', 'Alpha']);
      expect(_shown(tester, titles), <String>['Gamma', 'Beta', 'Alpha']);
    });

    testWidgets('a page dragged among pages sorted keeps them as they are '
        'shown, arranged from then on', (tester) async {
      final preferences = Preferences.inMemory(<String, Object?>{
        'library.order.pages': 'nameAscending',
      });
      await openSection(tester, preferences);
      expect(_shown(tester, titles), <String>['Alpha', 'Beta', 'Gamma']);

      final from = tester.getCenter(inPanes(find.text('Gamma')));
      final to =
          tester.getTopLeft(inPanes(find.text('Alpha'))) + const Offset(10, 1);
      await tester.dragFrom(from, to - from, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();

      expect(await stored(), <String>['Gamma', 'Alpha', 'Beta']);
      expect(_shown(tester, titles), <String>['Gamma', 'Alpha', 'Beta']);
      expect(preferences['library.order.pages'], isNull, reason: 'arranged');
    });

    Future<List<String>> pagesOf(String section) async => <String>[
      for (final page in await store.pages.listPages(section)) page.title,
    ];

    testWidgets('drop a page on a section to move it there, its tab with it', (
      tester,
    ) async {
      final notebook = (await store.library.listNotebooks()).single;
      final licht = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Licht',
      );
      await openSection(tester, Preferences.inMemory());
      // Gamma opened, and the picker summoned again over it.
      await tester.tap(inPanes(find.text('Gamma')));
      await tester.pumpAndSettle();
      await showPanes(tester);

      final from = tester.getCenter(inPanes(find.text('Gamma')));
      final to = tester.getCenter(inPanes(find.text('Licht')));
      await tester.dragFrom(from, to - from, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();

      expect(await pagesOf(licht.id), <String>['Gamma']);
      expect(await stored(), <String>['Beta', 'Alpha']);
      final tab = ProviderScope.containerOf(tester.element(find.byType(Picker)))
          .read(tabsProvider)
          .current;
      expect(tab.sectionId, licht.id);
      expect(tab.pageId, isNotNull);
    });

    testWidgets('a page held over another notebook shows its sections, to '
        'drop it into one', (tester) async {
      final chemie = await store.library.createNotebook(title: 'Chemie');
      final sauren = await store.library.createSection(
        notebookId: chemie.id,
        title: 'Säuren',
      );
      await openSection(tester, Preferences.inMemory());
      expect(inPanes(find.text('Säuren')), findsNothing);

      final drag = await tester.startGesture(
        tester.getCenter(inPanes(find.text('Gamma'))),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(-20, 5));
      await tester.pump();
      await drag.moveTo(tester.getCenter(inPanes(find.text('Chemie'))));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(inPanes(find.text('Säuren')), findsOneWidget);
      await drag.moveTo(tester.getCenter(inPanes(find.text('Säuren'))));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();

      expect(await pagesOf(sauren.id), <String>['Gamma']);
      expect(await stored(), <String>['Beta', 'Alpha']);
    });

    testWidgets('a page dropped on its own section stays as it was', (
      tester,
    ) async {
      await openSection(tester, Preferences.inMemory());
      final from = tester.getCenter(inPanes(find.text('Gamma')));
      final to = tester.getCenter(inPanes(find.text('Wellen')));
      await tester.dragFrom(from, to - from, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(await stored(), titles);
    });

    testWidgets('J and K move a section down and up', (tester) async {
      final notebook = (await store.library.listNotebooks()).single;
      await store.library.createSection(
        notebookId: notebook.id,
        title: 'Licht',
      );
      await openSection(tester, Preferences.inMemory());
      Future<List<String>> sections() async => <String>[
        for (final section in await store.library.listAllSections(notebook.id))
          section.title,
      ];

      expect(await sections(), <String>['Wellen', 'Licht']);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ, character: 'J');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(await sections(), <String>['Licht', 'Wellen']);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK, character: 'K');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(await sections(), <String>['Wellen', 'Licht']);
    });

    testWidgets('o orders the sections too, from their own column', (
      tester,
    ) async {
      final notebook = (await store.library.listNotebooks()).single;
      await store.library.createSection(
        notebookId: notebook.id,
        title: 'Akustik',
      );
      final preferences = Preferences.inMemory();
      await openSection(tester, preferences);
      const sections = <String>['Wellen', 'Akustik'];
      expect(_shown(tester, sections), sections);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyO, character: 'O');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Name, A to Z').last);
      await tester.pumpAndSettle();
      expect(_shown(tester, sections), <String>['Akustik', 'Wellen']);
      expect(preferences['library.order.sections'], 'nameAscending');

      // Moved while sorted, they stay as shown, arranged from then on.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK, character: 'K');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(
        <String>[
          for (final section in await store.library.listAllSections(
            notebook.id,
          ))
            section.title,
        ],
        <String>['Wellen', 'Akustik'],
      );
      expect(preferences['library.order.sections'], isNull);
    });

    testWidgets('drag a section above another', (tester) async {
      final notebook = (await store.library.listNotebooks()).single;
      await store.library.createSection(
        notebookId: notebook.id,
        title: 'Licht',
      );
      await openSection(tester, Preferences.inMemory());

      final from = tester.getCenter(inPanes(find.text('Licht')));
      final to =
          tester.getTopLeft(inPanes(find.text('Wellen'))) + const Offset(10, 1);
      await tester.dragFrom(from, to - from, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();

      expect(
        <String>[
          for (final section in await store.library.listAllSections(
            notebook.id,
          ))
            section.title,
        ],
        <String>['Licht', 'Wellen'],
      );
    });

    testWidgets('drag a notebook below another', (tester) async {
      await store.library.createNotebook(title: 'Chemie');
      await openSection(tester, Preferences.inMemory());

      final from = tester.getCenter(inPanes(find.text('Physik')));
      final to =
          tester.getBottomLeft(inPanes(find.text('Chemie'))) -
          const Offset(-10, 1);
      await tester.dragFrom(from, to - from, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();

      expect(
        (await store.library.listNotebooks()).map((book) => book.title),
        <String>['Chemie', 'Physik'],
      );
    });
  });
}
