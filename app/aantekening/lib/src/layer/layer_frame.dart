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

  /// How far out it is going, and where it set out from.
  double _from = 0;
  double _to = 0;

  /// What was last built of it, kept as it is while it goes.
  Widget? _shown;

  double get _out => _from + (_to - _from) * Motion.ease.transform(_run.value);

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
    if (to == _to) return;
    _from = _out;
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
    return ColoredBox(
      color: Palette.side,
      child: Flex(
        direction: side.upright ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (side == BarSide.top || side == BarSide.left) bar,
          Expanded(key: const ValueKey<String>('stage'), child: stage),
          if (side == BarSide.bottom || side == BarSide.right) bar,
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
    void to(double extent) => WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _go(ref.read(layerProvider).showing == null ? 0 : extent);
      }
    });
    if (place == null || upright) to(place == null ? 0 : width);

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
          if (place != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _layer.close,
              onSecondaryTap: _layer.close,
            ),
        ],
      ),
    );
    return ClipRect(
      child: AnimatedBuilder(
        animation: _run,
        builder: (context, _) {
          final out = _out;
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (layer != null)
                Align(
                  alignment: switch (side) {
                    BarSide.top => Alignment.topCenter,
                    BarSide.bottom => Alignment.bottomCenter,
                    BarSide.left => Alignment.centerLeft,
                    BarSide.right => Alignment.centerRight,
                  },
                  child: Transform.translate(
                    // The page staying, it is the layer that comes; else it is
                    // there already, and the page gives it free.
                    offset: moves ? Offset.zero : -_along(side, _to - out),
                    child: layer,
                  ),
                ),
              if (moves)
                Transform.translate(offset: _along(side, out), child: page)
              else
                ClipRRect(clipper: _Beside(side, out), child: page),
            ],
          );
        },
      ),
    );
  }

  static Offset _along(BarSide side, double by) => switch (side.inward) {
    AxisDirection.down => Offset(0, by),
    AxisDirection.up => Offset(0, -by),
    AxisDirection.right => Offset(by, 0),
    AxisDirection.left => Offset(-by, 0),
  };
}

/// What there is to see of the pages that stay in place, the layer [out] over
/// them: its edge there is a sheet's, with its corners.
class _Beside extends CustomClipper<RRect> {
  const _Beside(this.side, this.out);

  final BarSide side;
  final double out;

  @override
  RRect getClip(Size size) {
    final whole = Offset.zero & size;
    if (out <= 0) return RRect.fromRectXY(whole, 0, 0);
    final gap = Sizes.sheetGap;
    final seen = switch (side) {
      BarSide.top => Rect.fromLTRB(gap, out, size.width - gap, size.height),
      BarSide.bottom => Rect.fromLTRB(
        gap,
        0,
        size.width - gap,
        size.height - out,
      ),
      BarSide.left => Rect.fromLTRB(out, gap, size.width, size.height - gap),
      BarSide.right => Rect.fromLTRB(
        0,
        gap,
        size.width - out,
        size.height - gap,
      ),
    };
    return Corners.sheet.toRRect(seen);
  }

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
    final body = _Arriving(
      depth: places.length,
      place: place,
      child: Stack(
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
      ),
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

/// A place taking the stead of another: from the right if it is further on, and
/// from the left if it is back.
class _Arriving extends StatefulWidget {
  const _Arriving({
    required this.depth,
    required this.place,
    required this.child,
  });

  final int depth;
  final LayerPlace place;
  final Widget child;

  @override
  State<_Arriving> createState() => _ArrivingState();
}

class _ArrivingState extends State<_Arriving>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: Motion.arrive,
    value: 1,
  );
  double _side = 1;

  @override
  void didUpdateWidget(_Arriving old) {
    super.didUpdateWidget(old);
    if (identical(old.place, widget.place)) return;
    _side = widget.depth < old.depth ? -1 : 1;
    if (stillness(context)) {
      _run.value = 1;
    } else {
      _run.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _run,
    child: widget.child,
    builder: (context, child) {
      final there = Motion.ease.transform(_run.value);
      return Opacity(
        opacity: there,
        child: Transform.translate(
          offset: Offset(_side * 36 * (1 - there), 0),
          child: child,
        ),
      );
    },
  );
}
