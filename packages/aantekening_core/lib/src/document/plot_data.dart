/// A plot as it is kept: the formulas plotted, the sliders they depend
/// on, and the part of the plane shown.
library;

import 'package:meta/meta.dart';

import '../util/json_read.dart';

/// A formula in a plot, as LaTeX — however it was typed, as formulas on
/// a page are kept — in its colour, shown or hidden.
@immutable
final class PlotEntry {
  const PlotEntry({
    required this.latex,
    required this.color,
    this.hidden = false,
  });

  final String latex;

  /// Its colour, as ARGB.
  final int color;
  final bool hidden;

  PlotEntry copyWith({String? latex, int? color, bool? hidden}) => PlotEntry(
    latex: latex ?? this.latex,
    color: color ?? this.color,
    hidden: hidden ?? this.hidden,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'latex': latex,
    'color': color,
    if (hidden) 'hidden': true,
  };

  static PlotEntry fromJson(Map<String, Object?> json) => PlotEntry(
    latex: readString(json, 'latex'),
    color: readInt(json, 'color', 0xFF2D70B3),
    hidden: readBool(json, 'hidden'),
  );

  @override
  bool operator ==(Object other) =>
      other is PlotEntry &&
      other.latex == latex &&
      other.color == color &&
      other.hidden == hidden;

  @override
  int get hashCode => Object.hash(latex, color, hidden);
}

/// How far a slider goes: the formula `a = 2` is a slider, its value
/// that number, dragged from [min] to [max].
@immutable
final class PlotSlider {
  const PlotSlider({required this.name, this.min = -10, this.max = 10});

  final String name;
  final double min;
  final double max;

  PlotSlider copyWith({double? min, double? max}) =>
      PlotSlider(name: name, min: min ?? this.min, max: max ?? this.max);

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'min': min,
    'max': max,
  };

  static PlotSlider fromJson(Map<String, Object?> json) => PlotSlider(
    name: readString(json, 'name'),
    min: readDouble(json, 'min', -10),
    max: readDouble(json, 'max', 10),
  );

  @override
  bool operator ==(Object other) =>
      other is PlotSlider &&
      other.name == name &&
      other.min == min &&
      other.max == max;

  @override
  int get hashCode => Object.hash(name, min, max);
}

/// The part of the plane a plot shows.
@immutable
final class PlotWindow {
  const PlotWindow({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
  });

  /// −10 to 10 across, as tall as the plot needs at the same scale.
  static const PlotWindow standard = PlotWindow(
    xMin: -10,
    xMax: 10,
    yMin: -6,
    yMax: 6,
  );

  final double xMin;
  final double xMax;
  final double yMin;
  final double yMax;

  double get width => xMax - xMin;
  double get height => yMax - yMin;

  /// Moved by [dx] and [dy], in the plot's units.
  PlotWindow shifted(double dx, double dy) => PlotWindow(
    xMin: xMin + dx,
    xMax: xMax + dx,
    yMin: yMin + dy,
    yMax: yMax + dy,
  );

  /// Made [factor] times as large about ([x], [y]), which stays where it is
  /// — smaller than 1, closer in.
  PlotWindow zoomed(double factor, double x, double y) => PlotWindow(
    xMin: x + (xMin - x) * factor,
    xMax: x + (xMax - x) * factor,
    yMin: y + (yMin - y) * factor,
    yMax: y + (yMax - y) * factor,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'xMin': xMin,
    'xMax': xMax,
    'yMin': yMin,
    'yMax': yMax,
  };

  static PlotWindow fromJson(Map<String, Object?>? json) {
    if (json == null) return standard;
    final window = PlotWindow(
      xMin: readDouble(json, 'xMin', standard.xMin),
      xMax: readDouble(json, 'xMax', standard.xMax),
      yMin: readDouble(json, 'yMin', standard.yMin),
      yMax: readDouble(json, 'yMax', standard.yMax),
    );
    return window.width > 0 && window.height > 0 ? window : standard;
  }

  @override
  bool operator ==(Object other) =>
      other is PlotWindow &&
      other.xMin == xMin &&
      other.xMax == xMax &&
      other.yMin == yMin &&
      other.yMax == yMax;

  @override
  int get hashCode => Object.hash(xMin, xMax, yMin, yMax);
}

/// A plot: its formulas, its sliders and what it shows.
@immutable
final class PlotData {
  const PlotData({
    this.entries = const <PlotEntry>[],
    this.sliders = const <PlotSlider>[],
    this.window = PlotWindow.standard,
  });

  final List<PlotEntry> entries;
  final List<PlotSlider> sliders;
  final PlotWindow window;

  PlotData copyWith({
    List<PlotEntry>? entries,
    List<PlotSlider>? sliders,
    PlotWindow? window,
  }) => PlotData(
    entries: entries ?? this.entries,
    sliders: sliders ?? this.sliders,
    window: window ?? this.window,
  );

  /// The slider called [name], if there is one.
  PlotSlider? slider(String name) {
    for (final slider in sliders) {
      if (slider.name == name) return slider;
    }
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'entries': <Object?>[for (final entry in entries) entry.toJson()],
    if (sliders.isNotEmpty)
      'sliders': <Object?>[for (final slider in sliders) slider.toJson()],
    'window': window.toJson(),
  };

  static PlotData fromJson(Map<String, Object?> json) => PlotData(
    entries: <PlotEntry>[
      for (final entry in readObjectList(json, 'entries'))
        PlotEntry.fromJson(entry),
    ],
    sliders: <PlotSlider>[
      for (final slider in readObjectList(json, 'sliders'))
        PlotSlider.fromJson(slider),
    ],
    window: PlotWindow.fromJson(readObjectOrNull(json, 'window')),
  );

  @override
  bool operator ==(Object other) =>
      other is PlotData &&
      _same(other.entries, entries) &&
      _same(other.sliders, sliders) &&
      other.window == window;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(entries), Object.hashAll(sliders), window);

  static bool _same<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
