/// The window but for what is in it: the bar along one of its sides, the pages
/// beside that, and between them the layer, which the pages make room for.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/motion.dart';
import '../look/palette.dart';
import '../look/size_reporter.dart';
import 'bar_choices.dart';
import 'board.dart';
import 'board_view.dart';
import 'key_tips.dart';
import 'keys_view.dart';
import 'layer.dart';
import 'layer_path.dart';

/// [bar] along its side of the window, [child] in the rest, and the layer
/// coming out from between them. Without a bar, the layer says itself what it
/// is, as it does beside one that stands upright.
class LayerFrame extends ConsumerStatefulWidget {
  const LayerFrame({required this.child, this.bar, super.key});

  final Widget? bar;
  final Widget child;

  @override
  ConsumerState<LayerFrame> createState() => _LayerFrameState();
}

class _LayerFrameState extends ConsumerState<LayerFrame>
    with SingleTickerProviderStateMixin {
  /// How wide the layer is beside a bar that stands upright, and how much of
  /// the window it leaves.
  static const double _width = 460;
  static const double _left = 48;

  /// How much of the window's height it takes at most, and what it leaves.
  static const double _most = 0.68;

  /// The layer on its way out or in.
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: Motion.arrive,
    value: 1,
  )..addStatusListener(_ran);

  late final LayerController _layer = ref.read(layerProvider.notifier);

  /// How far out its edge is going, and where that set out from.
  double _from = 0;
  double _to = 0;

  /// How far the layer itself is still behind the bar's side of the window, as
  /// it comes over a page that stays in place, and as it goes. What opens in it
  /// is in its place at once: only the edge goes to where it ends then.
  double _behindFrom = 0;
  double _behindTo = 0;

  /// What was last built of it, kept as it is while it goes.
  Widget? _shown;

  double get _along => Motion.ease.transform(_run.value);
  double get _out => _from + (_to - _from) * _along;
  double get _behind => _behindFrom + (_behindTo - _behindFrom) * _along;

  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    _layer.covered = () => !(_route?.isCurrent ?? true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _layer
      ..covered = (() => false)
      ..closeUnseen();
    _run.dispose();
    super.dispose();
  }

  void _go(double to) {
    if (to == _to) {
      // Closed again before it had come out at all, by keys faster than a
      // frame: there is nothing to wait for.
      if (!_run.isAnimating) _ran(AnimationStatus.completed);
      return;
    }
    final (out, behind) = (_out, _behind);
    if (to == 0) {
      // Back behind the bar by all it was out, its end along the page's edge.
      _behindFrom = behind;
      _behindTo = _to;
    } else {
      // Its end along the page's edge as it comes; and if it turns out longer
      // on the way, on from where it is, the rest of it under the page.
      final along = math.max(0.0, to - out);
      _behindFrom = _to == 0 ? along : math.min(behind, along);
      _behindTo = 0;
    }
    _from = out;
    _to = to;
    if (stillness(context)) {
      _run.value = 1;
      _ran(AnimationStatus.completed);
    } else {
      _run.forward(from: 0);
    }
  }

  void _ran(AnimationStatus status) {
    // Gone: nothing of it is kept.
    if (status == AnimationStatus.completed && _to == 0 && _shown != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _to == 0) setState(() => _shown = null);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(layerProvider);
    final side = widget.bar == null ? BarSide.top : ref.watch(barSideProvider);
    final moves = ref.watch(pageGivesProvider) == PageGives.moves;
    final always = ref.watch(keyTipsProvider) == KeyTips.always;
    final stage = LayoutBuilder(
      builder: (context, constraints) => _stage(
        context,
        state,
        constraints.biggest,
        side: side,
        moves: moves,
        tips: always || state.tips,
      ),
    );
    final bar = widget.bar;
    if (bar == null) return stage;
    return CustomPaint(
      painter: const _Ground(),
      child: Flex(
        direction: side.upright ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // The bar comes last whichever side it is on, so that the shadow of
        // the page falls on what is behind it and not on its words.
        verticalDirection: side == BarSide.top
            ? VerticalDirection.up
            : VerticalDirection.down,
        textDirection: side == BarSide.left
            ? TextDirection.rtl
            : TextDirection.ltr,
        children: <Widget>[
          Expanded(key: const ValueKey<String>('stage'), child: stage),
          bar,
        ],
      ),
    );
  }

  Widget _stage(
    BuildContext context,
    LayerState state,
    Size area, {
    required BarSide side,
    required bool moves,
    required bool tips,
  }) {
    final place = state.showing;
    final upright = side.upright;
    final width = math.min(_width, math.max(0.0, area.width - _left));
    if (place != null) {
      _shown = TipsShown(
        shown: tips,
        child: _Layer(
          places: state.places,
          headed: upright || widget.bar == null,
          fills: upright,
          tips: tips,
        ),
      );
    }
    // How far out it is to be is known once it has been laid out; beside an
    // upright bar, at once.
    void to(double extent) {
      if (mounted) _go(ref.read(layerProvider).showing == null ? 0 : extent);
    }

    if (place == null || upright) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => to(place == null ? 0 : width),
      );
    }

    final most = math.max(area.height * _most, area.height - 420);
    final layer = _shown == null
        ? null
        : IgnorePointer(
            ignoring: place == null,
            child: upright
                ? SizedBox(width: width, height: area.height, child: _shown)
                : ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: area.width,
                      maxWidth: area.width,
                      maxHeight: math.min(most, area.height),
                    ),
                    child: SizeReporter(
                      onSize: (size) => to(size.height),
                      child: _shown,
                    ),
                  ),
          );
    final page = RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          widget.child,
          // A press on the page takes the layer away, and does nothing more.
          if (place != null && !place.leavesPage)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _layer.close,
              onSecondaryTap: _layer.close,
            ),
        ],
      ),
    );
    return AnimatedBuilder(
      animation: _run,
      builder: (context, _) {
        final out = _out;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: <Widget>[
            if (layer != null)
              ClipRect(
                child: Align(
                  alignment: switch (side) {
                    BarSide.top => Alignment.topCenter,
                    BarSide.bottom => Alignment.bottomCenter,
                    BarSide.left => Alignment.centerLeft,
                    BarSide.right => Alignment.centerRight,
                  },
                  child: Transform.translate(
                    // The page staying, it is the layer that comes; else it is
                    // there already, and the page gives it free.
                    offset: moves ? Offset.zero : -_towards(side, _behind),
                    child: layer,
                  ),
                ),
              ),
            // Over the bar and the layer, whichever of the two has moved.
            if (widget.bar != null)
              IgnorePointer(
                child: CustomPaint(painter: _SheetShadow(side, out)),
              ),
            if (moves)
              Transform.translate(offset: _towards(side, out), child: page)
            else
              ClipRRect(clipper: _Beside(side, out), child: page),
          ],
        );
      },
    );
  }

  /// [by] into the window from the [side] the bar is on.
  static Offset _towards(BarSide side, double by) => switch (side.inward) {
    AxisDirection.down => Offset(0, by),
    AxisDirection.up => Offset(0, -by),
    AxisDirection.right => Offset(by, 0),
    AxisDirection.left => Offset(-by, 0),
  };
}

/// What is behind the bar and the layer: the grey round the pages, a little
/// lighter towards the top, as if lit from there (ADR 71).
class _Ground extends CustomPainter {
  const _Ground();

  /// How far down the light reaches.
  static const double _reach = 240;

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Offset.zero & size;
    canvas.drawRect(
      whole,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color.lerp(Palette.side, Palette.white, 0.09)!,
            Palette.side,
          ],
        ).createShader(whole.topLeft & Size(size.width, _reach)),
    );
  }

  @override
  bool shouldRepaint(_Ground old) => false;
}

/// What there is to see of the pages, the layer [out] from [side]: a sheet that
/// goes on past the window's other sides, its corners soft on this one.
RRect _sheet(BarSide side, Size size, double out) {
  final seen = switch (side) {
    BarSide.top => Rect.fromLTRB(0, out, size.width, size.height),
    BarSide.bottom => Rect.fromLTRB(0, 0, size.width, size.height - out),
    BarSide.left => Rect.fromLTRB(out, 0, size.width, size.height),
    BarSide.right => Rect.fromLTRB(0, 0, size.width - out, size.height),
  };
  return Corners.pageBy(side.inward).toRRect(seen);
}

/// The shadow of the pages on what lies under them: soft at rest, and deeper
/// the further the layer is out, as they lie over that.
class _SheetShadow extends CustomPainter {
  const _SheetShadow(this.side, this.out);

  final BarSide side;
  final double out;

  /// How far out the layer is when the shadow is at its deepest.
  static const double _deep = 160;

  @override
  void paint(Canvas canvas, Size size) => Shadows.paint(
    canvas,
    _sheet(side, size, out),
    BoxShadow.lerpList(
      Shadows.window,
      Shadows.windowLifted,
      (out / _deep).clamp(0.0, 1.0),
    )!,
  );

  @override
  bool shouldRepaint(_SheetShadow old) => old.side != side || old.out != out;
}

/// The pages that stay in place, the layer [out] over them: cut to the sheet
/// there is still to see of them.
class _Beside extends CustomClipper<RRect> {
  const _Beside(this.side, this.out);

  final BarSide side;
  final double out;

  @override
  RRect getClip(Size size) => _sheet(side, size, out);

  @override
  bool shouldReclip(_Beside old) => old.out != out || old.side != side;
}

/// What the layer shows: its way here, where the bar does not say it; the
/// place itself; and the keys that go on from it, while keys are named.
class _Layer extends StatelessWidget {
  const _Layer({
    required this.places,
    required this.headed,
    required this.fills,
    required this.tips,
  });

  /// The places opened, the last of which shows.
  final List<LayerPlace> places;
  final bool headed;

  /// Whether it is as tall as the window, whatever is in it.
  final bool fills;
  final bool tips;

  @override
  Widget build(BuildContext context) {
    final place = places.last;
    final body = Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        // A view something else was opened over is kept as it is, for coming
        // back to; a layer of keys is made anew, for what they do by then.
        for (final each in places)
          if (each is ViewPlace || identical(each, place))
            Offstage(
              key: ObjectKey(each),
              offstage: !identical(each, place),
              child: TickerMode(
                enabled: identical(each, place),
                child: _placed(each),
              ),
            ),
      ],
    );
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (headed)
            const SizedBox(
              height: Sizes.head,
              child: Padding(
                padding: EdgeInsets.fromLTRB(26, 4, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: LayerPath(),
                ),
              ),
            ),
          if (fills) Expanded(child: body) else Flexible(child: body),
          if (tips)
            switch (place) {
              ViewPlace(:final tips) => ValueListenableBuilder<List<String>>(
                valueListenable: tips,
                builder: (context, tips, _) => _foot(tips),
              ),
              BoardPlace(:final board) => _foot(board().tips),
              _ => _foot(const <String>['h j k l  go', 'Enter  opens']),
            },
        ],
      ),
    );
  }

  static Widget _placed(LayerPlace place) {
    const padding = EdgeInsets.fromLTRB(14, 4, 14, 10);
    final shown = switch (place) {
      KeysPlace() => KeysView(place),
      BoardPlace() => BoardView(place),
      ViewPlace(:final builder) => builder(place),
      _ => const SizedBox.shrink(),
    };
    return place is! ViewPlace || place.scrolls
        ? SingleChildScrollView(padding: padding, child: shown)
        : Padding(padding: padding, child: shown);
  }

  /// The keys of the place, and those that work wherever one is.
  Widget _foot(List<String> tips) => TipsFoot(<String>[
    ...tips,
    places.length > 1 ? 'Bksp  back' : 'Bksp  away',
    'Esc  to the page',
    '?  hides these',
  ]);
}
