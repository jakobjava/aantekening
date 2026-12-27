import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aantekening/src/look/controls.dart';
import 'package:aantekening/src/look/palette.dart';
import 'package:aantekening/src/settings/settings_pane.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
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
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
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
}
