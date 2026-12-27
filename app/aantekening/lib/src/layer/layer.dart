/// The layer: everything the app can do, on one ground beside the bar that the
/// page moves away from (ADR 70). What is in it is a stack of places — the
/// menu, the pages, a pen's colours — each opened from the one before, and a
/// key goes back.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../modes/key_catch.dart';
import '../modes/mode_keys.dart';
import 'field_cursor.dart';
import 'key_tips.dart';

/// A word of the way to where one is, after a place's own name: the notebook
/// the pages listed are in, say, in its colour.
typedef PathPart = ({String name, Color? colour});

/// Something the layer shows, and what takes the keys while it is on top.
abstract class LayerPlace {
  /// The key that opened it, as [ModeKey.of] names it.
  String get pressed;

  /// What it is called on the way here.
  String get title;

  /// Takes [pressed], saying whether it had anything for it: what it has not,
  /// the layer takes, for going back and away.
  bool press(String pressed);

  /// Whether [pressed], which it did not take, goes on to a field of its own:
  /// it is typed there.
  bool typed(String pressed) => false;

  /// Whether the page beneath takes the pointer as ever, rather than a press on
  /// it taking the layer away.
  bool get leavesPage => false;

  /// Whether it is a strip beside the bar that stays while one goes on with the
  /// page: the bar says what it always does, and a key it has nothing for is the
  /// page's, the strip gone.
  bool get strip => false;

  /// Whether the keys are still for it: not once one has gone on, by the
  /// pointer, to something else that takes them.
  bool get heard => true;

  /// Called as the layer goes with Esc, for what was only being looked at to
  /// be put back.
  void left() {}
}

/// A place that is a layer of keys: each does something, or opens the next.
class KeysPlace extends LayerPlace {
  KeysPlace(this.pressed, this.layer, this._layer, {String? at})
    : cursor = FieldCursor(at: at);

  @override
  final String pressed;

  /// What each key does there just now.
  final KeyLayer Function() layer;
  final LayerController _layer;

  /// Where the arrows are, for the hand that does not know the letters.
  final FieldCursor cursor;

  @override
  late final String title = layer().title;

  static const Map<String, AxisDirection> _moves = <String, AxisDirection>{
    ModeKey.up: AxisDirection.up,
    ModeKey.down: AxisDirection.down,
    ModeKey.left: AxisDirection.left,
    ModeKey.right: AxisDirection.right,
    'k': AxisDirection.up,
    'j': AxisDirection.down,
    'h': AxisDirection.left,
    'l': AxisDirection.right,
  };

  @override
  bool press(String pressed) {
    if (layer().actionFor(pressed) case final action?) {
      _layer.take(action);
      return true;
    }
    // The keys the layer has no other use for move the cursor.
    if (_moves[pressed] case final way?) {
      cursor.move(way);
      return true;
    }
    if (pressed == ModeKey.enter) {
      cursor.enter();
      return true;
    }
    return false;
  }
}

/// A place with a view of its own, which takes the keys once it is there: those
/// pressed before are kept for it, so none is lost however fast they follow.
class ViewPlace extends LayerPlace {
  ViewPlace(
    this.title, {
    required this.pressed,
    required this.builder,
    this.scrolls = true,
    this._onLeft,
  });

  @override
  final String pressed;

  @override
  final String title;

  /// Builds its view, which is to [attach].
  final Widget Function(ViewPlace place) builder;

  /// Whether the layer scrolls it, rather than it what is in it.
  final bool scrolls;
  final VoidCallback? _onLeft;

  /// The way on from its name, as it says.
  final ValueNotifier<List<PathPart>> path = ValueNotifier<List<PathPart>>(
    const <PathPart>[],
  );

  /// The keys it answers to, each with two spaces and what it does, as it says:
  /// shown while keys are named.
  final ValueNotifier<List<String>> tips = ValueNotifier<List<String>>(
    const <String>[],
  );

  bool Function(String pressed)? _taker;
  bool Function(String pressed)? _typed;
  final List<String> _waiting = <String>[];

  /// Hands the keys to [taker] from now on, those kept first. One with a field
  /// says of a key it does not take whether that is [typed] there; those that
  /// came before the field did are given to [ahead], for it to have them.
  void attach(
    bool Function(String pressed) taker, {
    bool Function(String pressed)? typed,
    ValueChanged<String>? ahead,
  }) {
    _taker = taker;
    _typed = typed;
    final waiting = List<String>.of(_waiting);
    _waiting.clear();
    waiting.forEach(ahead ?? taker);
  }

  /// Says what its way on is and which keys there are, once what is being
  /// built has been.
  void says({
    required List<String> tips,
    List<PathPart> path = const <PathPart>[],
  }) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!listEquals(this.path.value, path)) this.path.value = path;
    if (!listEquals(this.tips.value, tips)) this.tips.value = tips;
  });

  @override
  bool typed(String pressed) => _typed?.call(pressed) ?? false;

  @override
  bool press(String pressed) {
    if (_taker case final taker?) return taker(pressed);
    if (pressed == ModeKey.escape) return false;
    _waiting.add(pressed);
    return true;
  }

  @override
  void left() => _onLeft?.call();
}

/// The layer as it is: the places opened, the last on top; whether it shows,
/// or only takes keys as yet; and whether it names the keys.
@immutable
class LayerState {
  const LayerState({
    this.places = const <LayerPlace>[],
    this.shown = false,
    this.tips = false,
  });

  final List<LayerPlace> places;
  final bool shown;
  final bool tips;

  bool get isOpen => places.isNotEmpty;

  /// What shows, if anything does.
  LayerPlace? get showing => shown ? places.lastOrNull : null;
}

/// Opens the layer, takes the keys while it is open — straight from the
/// keyboard, so none is lost however fast they come — and closes it.
class LayerController extends Notifier<LayerState> {
  /// How long the keys pause, in a sequence half way, before the layer shows
  /// what comes next.
  static const Duration _pause = Duration(milliseconds: 420);

  KeyCatch? _catch;
  Timer? _waiting;

  /// The key of the action running, which may open a place on this one.
  String? _running;

  /// Whether something lies over the window, a dialog say, whose the keys
  /// are: as what shows the layer tells it.
  bool Function() covered = () => false;

  /// Where the cursor last was in each layer of keys, by the layer's name.
  final Map<String, String> _lastAt = <String, String>{};

  @override
  LayerState build() {
    ref.onDispose(_letGo);
    return const LayerState();
  }

  void _letGo() {
    _waiting?.cancel();
    _catch?.release();
    _catch = null;
  }

  /// Opens [layer], which [pressed] opened: at once, or with [atOnce] false
  /// once the keys pause.
  void openKeys(
    String pressed,
    KeyLayer Function() layer, {
    bool atOnce = true,
  }) => open(
    KeysPlace(pressed, layer, this, at: _lastAt[layer().title]),
    atOnce: atOnce,
  );

  /// Opens [place]: on top of what is open, if something there opened it,
  /// else in its stead.
  void open(LayerPlace place, {bool atOnce = true}) {
    final onTop = _running != null && state.isOpen;
    _waiting?.cancel();
    _catch ??= KeyCatch(press);
    // What opens from something showing shows at once.
    final shown = atOnce || (onTop && state.shown);
    if (!shown) _waiting = Timer(_pause, _show);
    state = LayerState(
      places: List<LayerPlace>.unmodifiable(<LayerPlace>[
        if (onTop) ...state.places,
        place,
      ]),
      shown: shown,
      tips: state.isOpen && state.tips,
    );
  }

  void _show() {
    if (!state.isOpen || state.shown) return;
    state = LayerState(places: state.places, shown: true, tips: state.tips);
  }

  /// Takes [pressed] as if it had come from the keyboard, saying whether it
  /// did: for a key that came before the layer was open, with the one that
  /// opens it still held.
  bool press(String pressed) {
    if (!state.isOpen || covered()) return false;
    final place = state.places.last;
    if (!place.heard) {
      close();
      return false;
    }
    // What a place opens with it lies on that place.
    var taken = false;
    _onTop(pressed, () => taken = place.press(pressed));
    if (taken) return true;
    // A field's own shortcuts are typed in it as its letters are.
    if (place.typed(pressed)) return false;
    // A shortcut is one wherever one is: the layer goes, and it runs.
    if (pressed.startsWith('Ctrl+')) {
      close();
      return false;
    }
    switch (pressed) {
      case ModeKey.escape:
        for (final each in state.places.reversed) {
          each.left();
        }
        close();
      case ModeKey.backspace:
        back();
      case '?' when state.shown:
        toggleTips();
      case _ when place.strip:
        close();
        return false;
      // A key a sequence has nothing for ends it, as in vim; one the layer
      // has nothing for does nothing.
      case _ when !state.shown:
        close();
    }
    return true;
  }

  /// Names the keys, or no longer.
  void toggleTips() => state = LayerState(
    places: state.places,
    shown: state.shown,
    tips: !state.tips,
  );

  /// Goes back to the place this one was opened from, or closes the first.
  /// What was only being looked at in it is put back.
  void back() {
    if (!state.isOpen) return;
    state.places.last.left();
    if (state.places.length < 2) return close();
    _remember(state.places.last);
    state = LayerState(
      places: List<LayerPlace>.unmodifiable(
        state.places.take(state.places.length - 1),
      ),
      shown: state.shown,
      tips: state.tips,
    );
  }

  /// Runs [action], or opens its layer. What it runs may open a place, which
  /// then lies on this one; if it does not, the layer has done its work — or,
  /// a menu opened over a view of its own, that menu has.
  void take(KeyAction action) {
    if (!state.isOpen || !action.enabled) return;
    // Come back to, it is where one went on from; naming the keys goes on
    // to nothing.
    if (state.places.last case final KeysPlace place
        when action.listed && action.key != '?') {
      place.cursor.put(action.key);
    }
    if (action.layer case final next?) {
      _onTop(action.key, () => openKeys(action.key, next, atOnce: state.shown));
      return;
    }
    if (action.stays) {
      action.run!();
      again();
      return;
    }
    final places = state.places;
    try {
      _onTop(action.key, action.run!);
    } finally {
      if (identical(state.places, places)) done();
    }
  }

  /// The layer has done its work: it goes, or if it was opened over a view of its
  /// own, only what lies on that does.
  void done() {
    final view = state.places.lastIndexWhere((place) => place is ViewPlace);
    if (view < 0) return close();
    state = LayerState(
      places: List<LayerPlace>.unmodifiable(state.places.take(view + 1)),
      shown: state.shown,
      tips: state.tips,
    );
  }

  void _onTop(String pressed, VoidCallback run) {
    final before = _running;
    _running = pressed;
    try {
      run();
    } finally {
      _running = before;
    }
  }

  /// The key of the action running, or [otherwise]: what a place it opens
  /// says opened it.
  String openedBy(String otherwise) => _running ?? otherwise;

  /// Runs [open] for a place that opens another on itself.
  void onTop(VoidCallback open) => _onTop('', open);

  /// Shows what is open again, something in it having changed.
  void again() {
    if (!state.isOpen) return;
    state = LayerState(
      places: state.places,
      shown: state.shown,
      tips: state.tips,
    );
  }

  void _remember(LayerPlace place) {
    if (place is KeysPlace) {
      final layer = place.layer();
      // Where something is chosen, it starts at what is.
      if (!layer.keepsPlace ||
          layer.actions.any((action) => action.checked ?? false)) {
        return;
      }
      if (place.cursor.putOn case final at?) _lastAt[place.title] = at;
    }
  }

  /// Takes the layer away, the keys going where they went before.
  void close() {
    if (!state.isOpen) return;
    if (ref.mounted) state.places.forEach(_remember);
    _letGo();
    state = const LayerState();
  }

  /// Takes a strip away, what it was for being done with.
  void closeStrip() {
    if (ref.mounted && (state.places.lastOrNull?.strip ?? false)) close();
  }

  /// Lets the keys go as the window goes from under it, unclosed.
  void closeUnseen() {
    _letGo();
    // The window may go as everything does.
    if (ref.mounted && state.isOpen) {
      scheduleMicrotask(() {
        if (ref.mounted) state = const LayerState();
      });
    }
  }
}

final layerProvider = NotifierProvider<LayerController, LayerState>(
  LayerController.new,
);

/// The keys of a view, which are a [KeyLayer] too: how one that is pressed
/// finds what it does, as many times as the number before it says.
class ViewKeys {
  final KeyCount _count = KeyCount();

  /// Takes [pressed] by [keys], saying whether it did.
  bool press(BuildContext context, KeyLayer keys, String pressed) {
    if (_count.take(pressed)) return true;
    final action = keys.actionFor(pressed);
    if (action == null || !action.enabled) {
      _count.clear();
      return false;
    }
    if (action.layer case final next?) {
      _count.clear();
      openKeyLayer(
        context,
        pressed: pressed,
        layer: next,
        atOnce: !action.waits,
      );
    } else {
      _count.run(action);
    }
    return true;
  }

  /// What the foot of the layer says of [keys].
  static List<String> tipsOf(KeyLayer keys) => <String>[
    for (final action in keys.actions)
      if (action.enabled && action.listed)
        '${KeyCap.nameOf(action.written ?? action.key)}  ${action.label}',
  ];
}

/// Opens [layer] in the window [context] is in, which [pressed] opened: the
/// keys go to it from now on, until one runs something or takes it away.
void openKeyLayer(
  BuildContext context, {
  required String pressed,
  required KeyLayer Function() layer,
  bool atOnce = false,
}) => ProviderScope.containerOf(
  context,
  listen: false,
).read(layerProvider.notifier).openKeys(pressed, layer, atOnce: atOnce);
