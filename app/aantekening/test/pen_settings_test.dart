import 'dart:io';

import 'package:aantekening/src/commands/command_keys.dart';
import 'package:aantekening/src/editor/page_editor.dart';
import 'package:aantekening/src/editor/pen_preferences.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/settings/pen_settings.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_harness.dart';

void main() {
  testWidgets('the page draws as the pen was set to', (tester) async {
    final assets = Directory.systemTemp.createTempSync('aantekening_pen_');
    final store = AantekeningStore.inMemory(assetDirectory: assets);
    addTearDown(() async {
      await store.close();
      assets.deleteSync(recursive: true);
    });
    final pageId = (await tester.runAsync(() async {
      final notebook = await store.library.createNotebook(title: 'Notes');
      final section = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Section',
      );
      return (await store.pages.createPage(sectionId: section.id)).id;
    }))!;

    await openEditor(
      tester,
      store,
      pageId,
      preferences: Preferences.inMemory(<String, Object?>{
        'pen.smoothing': 'strong',
        'pen.firstButton': 'scroll',
        'pen.shapesOnHold': false,
      }),
    );

    final canvas = tester.widget<InfiniteCanvas>(find.byType(InfiniteCanvas));
    expect(canvas.penButtons.first, PenButtonAction.scroll);
    expect(
      canvas.penButtons.second,
      PenButtonAction.lasso,
      reason: 'as it starts',
    );
    expect(canvas.shapesOnHold, isFalse);
    expect(
      tester
          .widget<InfiniteCanvas>(find.byType(InfiniteCanvas))
          .controller
          .inkSmoothing,
      PenSmoothing.strong.pixels,
    );
  });

  testWidgets('a page opened once the pens were read takes them as they '
      'were kept, keeping nothing half set', (tester) async {
    final assets = Directory.systemTemp.createTempSync('aantekening_pen_');
    final store = AantekeningStore.inMemory(assetDirectory: assets);
    addTearDown(() async {
      await store.close();
      assets.deleteSync(recursive: true);
    });
    final pageId = (await tester.runAsync(() async {
      final notebook = await store.library.createNotebook(title: 'Notes');
      final section = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Section',
      );
      return (await store.pages.createPage(sectionId: section.id)).id;
    }))!;
    const kept = <String, Object?>{
      'pen': <String, Object?>{'color': 0xFF1A73E8, 'width': 5.0},
      'highlighter': <String, Object?>{'color': 0xFF34A853, 'width': 30.0},
    };
    final preferences = Preferences.inMemory(<String, Object?>{
      'pen.ink': kept,
    });
    final saved = <Object?>[];
    final passOn = FlutterError.onError;
    final reported = <FlutterErrorDetails>[];
    FlutterError.onError = (details) {
      reported.add(details);
      passOn?.call(details);
    };
    addTearDown(() => FlutterError.onError = passOn);

    // The page is opened only once the preferences have been read, as it
    // is in the app: the pens are there as it is built.
    final show = ValueNotifier<bool>(false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeProvider.overrideWith((ref) async => store),
          preferencesProvider.overrideWith((ref) async => preferences),
        ],
        child: MaterialApp(
          theme: AppTheme.desk(),
          home: Consumer(
            builder: (context, ref, _) {
              ref.listen(inkPensProvider, (_, pens) => saved.add(pens));
              return ValueListenableBuilder<bool>(
                valueListenable: show,
                builder: (context, shown, _) =>
                    shown && ref.watch(preferencesProvider).hasValue
                    ? CommandKeys(
                        child: Scaffold(body: PageEditor(pageId: pageId)),
                      )
                    : const SizedBox.shrink(),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    saved.clear();
    show.value = true;
    await tester.pumpAndSettle();

    expect(reported, isEmpty, reason: reported.join('\n'));
    final canvas = tester.widget<InfiniteCanvas>(find.byType(InfiniteCanvas));
    expect(canvas.controller.penSettings.color, 0xFF1A73E8);
    expect(canvas.controller.highlighterSettings.color, 0xFF34A853);
    // Neither was kept again on the way, the one set without the other.
    expect(saved, isEmpty);
    expect(preferences['pen.ink'], kept);
  });

  testWidgets('the settings set the pen, and tell its buttons apart', (
    tester,
  ) async {
    final preferences = Preferences.inMemory();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWith((ref) async => preferences),
        ],
        child: MaterialApp(
          theme: AppTheme.desk(),
          home: const Scaffold(
            body: SingleChildScrollView(child: PenSettingsPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Each drop-down shows only what is chosen, until it is opened.
    expect(find.text('Medium'), findsNothing);
    expect(find.text('Scroll'), findsNothing);
    for (final setting in <Finder>[
      find.text(PenSmoothing.off.label),
      find.text('Medium'),
      find.text(PenButtonAction.lasso.label),
      find.text('Scroll'),
      find.text('Hold the pen still to make a shape'),
    ]) {
      await tester.ensureVisible(setting);
      await tester.pumpAndSettle();
      await tester.tap(setting);
      await tester.pumpAndSettle();
    }
    expect(preferences['pen.smoothing'], 'medium');
    expect(preferences['pen.secondButton'], 'scroll');
    expect(preferences['pen.shapesOnHold'], false);

    // A pen pressed with its first button held over the page says so.
    await tester.ensureVisible(find.text('First button'));
    await tester.pumpAndSettle();
    final pen = await tester.startGesture(
      tester.getCenter(find.text('First button')),
      kind: PointerDeviceKind.stylus,
      buttons: kPrimaryButton | kPrimaryStylusButton,
    );
    await pen.up();
    await tester.pumpAndSettle();
    expect(find.text('Just pressed'), findsOneWidget);
  });
}
