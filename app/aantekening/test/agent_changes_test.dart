import 'package:aantekening/src/editor/agent_changes_view.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_harness.dart';

/// What agents changed on a page, shown on it and listed, each to be
/// undone, redone and kept (ADR 59).
void main() {
  late AantekeningStore store;
  late String pageId;
  useTestPage((made, id) {
    store = made;
    pageId = id;
  });

  /// The page, its box's "twice the length" replaced by an agent.
  Future<void> saveChangedPage(WidgetTester tester) => tester.runAsync(() {
    final page = PageDocument(
      id: pageId,
      elements: <NoteElement>[
        TextElement(
          id: 'b',
          frame: const Frame(x: 40, y: 200, width: 400, height: 60),
          createdAt: 0,
          updatedAt: 0,
          blocks: <TextBlock>[
            TextBlock.plain('The wavelength is twice the length.'),
          ],
        ),
      ],
    );
    final edit = AgentEdit(
      page,
      const AgentChange(
        id: 'c1',
        by: 'Claude Code',
        at: 1796000000000,
        why: 'Wrote it as a formula',
      ),
    )..replace('twice the length', r'$\lambda = 2L$');
    return store.pages.saveDocument(pageId, edit.finish());
  });

  CanvasController canvasOf(WidgetTester tester) =>
      tester.widget<InfiniteCanvas>(find.byType(InfiniteCanvas)).controller;

  String shown(WidgetTester tester) =>
      (canvasOf(tester).document.elementById('b')! as TextElement).blocks
          .map((block) => block.plainText)
          .join('\n');

  testWidgets('shown only if asked, then tinted and marked in the text', (
    tester,
  ) async {
    await saveChangedPage(tester);
    final preferences = Preferences.inMemory();
    await openEditor(tester, store, pageId, preferences: preferences);
    expect(shown(tester), r'The wavelength is \lambda = 2L.');
    expect(textBox(tester).agentMarks, isNull);
    expect(find.byType(AgentChangesBadge), findsNothing);

    // From the menu: View, Agent changes.
    await press(tester, LogicalKeyboardKey.space);
    await typeKeys(tester, 'za');
    expect(preferences['view.agentChanges'], isTrue);
    final marks = textBox(tester).agentMarks!.single;
    expect(marks.added.single.change, 'c1');
    expect(marks.hidden.single.text, 'twice the length');
    expect(find.byType(AgentChangesBadge), findsOneWidget);
    expect(find.text('1 change by an agent'), findsOneWidget);
  });

  testWidgets('undone and redone from the list, and with Ctrl+Z', (
    tester,
  ) async {
    await saveChangedPage(tester);
    await openEditor(tester, store, pageId);

    showAgentChanges(
      tester.element(find.byType(InfiniteCanvas)),
      canvasOf(tester),
    ).ignore();
    await tester.pumpAndSettle();
    expect(find.text('Wrote it as a formula'), findsOneWidget);
    expect(find.textContaining('hid “twice the length”'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(shown(tester), 'The wavelength is twice the length.');
    expect(find.text('Redo'), findsOneWidget);

    await tester.tap(find.text('Redo'));
    await tester.pumpAndSettle();
    expect(shown(tester), r'The wavelength is \lambda = 2L.');

    await tester.tap(find.text('Keep'));
    await tester.pumpAndSettle();
    expect(canvasOf(tester).document.agentChanges, isEmpty);
    expect(find.text('No agent has changed this page.'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.escape);
    canvasOf(tester).undo();
    await tester.pump();
    expect(canvasOf(tester).document.agentChanges.single.id, 'c1');
  });

  testWidgets('what the person types in a changed box is kept with the '
      'change', (tester) async {
    await saveChangedPage(tester);
    await openEditor(tester, store, pageId);
    final canvas = canvasOf(tester);
    final box = canvas.document.elementById('b')! as TextElement;
    final block = box.blocks.single;
    // ", always" typed before the full stop.
    canvas.replaceElement(
      box.copyWith(
        blocks: <TextBlock>[
          block.copyWith(
            runs: <TextRun>[
              ...block.runs.take(block.runs.length - 1),
              const TextRun(', always.'),
            ],
          ),
        ],
      ),
    );
    final undone = canvas.document.withAgentChangeSwitched('c1', on: false);
    expect(
      (undone.elementById('b')! as TextElement).blocks.single.plainText,
      'The wavelength is twice the length, always.',
    );
  });

  test('a change is described by what it did', () {
    final page = (AgentEdit(
      PageDocument(
        id: 'p',
        elements: <NoteElement>[
          TextElement(
            id: 'b',
            frame: const Frame(x: 0, y: 0, width: 100, height: 40),
            createdAt: 0,
            updatedAt: 0,
            blocks: <TextBlock>[TextBlock.plain('one two three')],
          ),
        ],
      ),
      const AgentChange(id: 'c1', by: 'opencode', at: 0),
    )..replace('two', 'zwei')).finish();
    expect(describeChange(page, 'c1'), <String>['added text', 'hid “two”']);
  });
}
