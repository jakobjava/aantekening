/// Where the bar lies, and with it the layer; and what the page does as the
/// layer opens.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences.dart';

/// The side of the window the bar lies along, the layer beside it.
enum BarSide {
  top('Top', AxisDirection.down),
  bottom('Bottom', AxisDirection.up),
  left('Left', AxisDirection.right),
  right('Right', AxisDirection.left);

  const BarSide(this.label, this.inward);

  final String label;

  /// The way into the window from it: the way the page moves.
  final AxisDirection inward;

  /// Whether it stands upright, at the left or the right.
  bool get upright => this == left || this == right;
}

/// Where this person has the bar, remembered between sessions.
class BarSideChoice extends EnumPreference<BarSide> {
  @override
  String get key => 'bar.side';

  @override
  List<BarSide> get values => BarSide.values;

  @override
  BarSide get initial => BarSide.top;

  void choose(BarSide side) => save(side);
}

final barSideProvider = NotifierProvider<BarSideChoice, BarSide>(
  BarSideChoice.new,
);

/// What the page does as the layer opens.
enum PageGives {
  moves('Moves along'),
  stays('Stays in place');

  const PageGives(this.label);

  final String label;
}

/// What the page does as the layer opens, as this person chose it; until they
/// do, as is best where the bar lies: at the top and the left what begins a
/// page would be covered if it stayed.
class PageGivesChoice extends PreferenceNotifier<PageGives> {
  @override
  String get key => 'layer.page';

  static PageGives _best(BarSide side) => switch (side) {
    BarSide.top || BarSide.left => PageGives.moves,
    BarSide.bottom || BarSide.right => PageGives.stays,
  };

  @override
  PageGives decode(Object? saved) =>
      PageGives.values.asNameMap()[saved] ?? _best(ref.watch(barSideProvider));

  @override
  Object? encode(PageGives value) => value.name;

  void choose(PageGives gives) => save(gives);
}

final pageGivesProvider = NotifierProvider<PageGivesChoice, PageGives>(
  PageGivesChoice.new,
);
