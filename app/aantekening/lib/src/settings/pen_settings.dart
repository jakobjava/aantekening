/// How the pen draws: steadying its line, what its buttons do, and shapes.
library;

import 'dart:math' as math;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/pen_preferences.dart';
import '../look/band.dart';
import '../look/palette.dart';
import 'setting_rows.dart';

/// The pen page of the settings.
class PenSettingsPage extends ConsumerStatefulWidget {
  const PenSettingsPage({super.key});

  @override
  ConsumerState<PenSettingsPage> createState() => _PenSettingsPageState();
}

class _PenSettingsPageState extends ConsumerState<PenSettingsPage> {
  /// The button last pressed with the pen over the page, to tell which is
  /// which: true for the first, false for the second.
  bool? _pressed;

  void _onPointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.stylus) return;
    final pressed = event.buttons & kPrimaryStylusButton != 0
        ? true
        : event.buttons & kSecondaryStylusButton != 0
        ? false
        : null;
    if (pressed != null) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final pen = ref.watch(penPreferencesProvider);
    final change = ref.read(penPreferencesProvider.notifier);

    Widget button({required bool first}) => ChoiceRow<PenButtonAction>(
      label: first ? 'First button' : 'Second button',
      about: _pressed == first ? 'Just pressed' : null,
      choices: PenButtonAction.values,
      selected: first ? pen.buttons.first : pen.buttons.second,
      labelOf: (action) => action.label,
      onSelected: (action) => change.setButton(first: first, action: action),
    );

    return Listener(
      onPointerDown: _onPointerDown,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SettingsSection(
            title: 'Line',
            children: <Widget>[
              ChoiceRow<PenSmoothing>(
                label: 'Smoothing',
                about:
                    'The line trails the pen a little, as if pulled along on '
                    'a string, so a shaking hand draws it steady. The '
                    'stronger, the steadier, and the rounder small letters '
                    'come out.',
                choices: PenSmoothing.values,
                selected: pen.smoothing,
                labelOf: (smoothing) => smoothing.label,
                sightOf: _SmoothSight.new,
                onSelected: change.setSmoothing,
              ),
            ],
          ),
          SettingsSection(
            title: 'Buttons',
            description:
                'What the pen does touching the page with a button held, '
                'whatever tool is in hand. Press a button with the pen over '
                'this page to see which it is. The other end of a pen, '
                'where it has one, always erases.',
            children: <Widget>[button(first: true), button(first: false)],
          ),
          SettingsSection(
            title: 'Shapes',
            children: <Widget>[
              SwitchRow(
                label: 'Hold the pen still to make a shape',
                about:
                    'Held still for half a second at the end of a stroke, '
                    'the stroke becomes the line, arrow or outline it was '
                    'drawn as, and the pen then reshapes it until it lifts.',
                value: pen.shapesOnHold,
                onChanged: change.setShapesOnHold,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A line as an unsteady hand draws it, as steady as [smoothing] makes it.
class _SmoothSight extends StatelessWidget {
  const _SmoothSight(this.smoothing);

  final PenSmoothing smoothing;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(34, 16),
    painter: _SmoothPainter(
      shake: switch (smoothing) {
        PenSmoothing.off => 1,
        PenSmoothing.light => 0.55,
        PenSmoothing.medium => 0.25,
        PenSmoothing.strong => 0,
      },
      colour: OnCursorBand.of(context) ? Palette.text : Palette.quiet,
    ),
  );
}

class _SmoothPainter extends CustomPainter {
  const _SmoothPainter({required this.shake, required this.colour});

  /// How much of the hand's shaking is left, up to 1.
  final double shake;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Path();
    for (var x = 0.0; x <= size.width; x += 0.5) {
      final along = x / size.width;
      final y =
          size.height * (0.5 - 0.32 * math.sin(along * 2 * math.pi)) +
          shake * (1.5 * math.sin(x * 1.9) + 1.1 * math.sin(x * 3.1 + 1));
      x == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = colour,
    );
  }

  @override
  bool shouldRepaint(_SmoothPainter old) =>
      old.shake != shake || old.colour != colour;
}
