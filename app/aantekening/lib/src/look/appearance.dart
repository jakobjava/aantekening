/// How the interface looks, as chosen in the settings: its size, the one
/// thing about the chalk look there is to choose (ADR 61) — remembered
/// between sessions.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences.dart';

/// Everything about how the interface looks that can be chosen.
@immutable
class Appearance {
  const Appearance({this.scale = 1});

  /// How large everything is drawn, 1 being as designed.
  final double scale;

  /// The sizes offered.
  static const List<double> scales = <double>[0.9, 1, 1.1, 1.25, 1.5];

  Appearance copyWith({double? scale}) =>
      Appearance(scale: scale ?? this.scale);

  Map<String, Object?> toJson() => <String, Object?>{'scale': scale};

  /// Reads what [toJson] wrote, leniently: what is missing or not understood
  /// is left as it starts. What older versions kept beside the size — light
  /// or dark, colours, an accent, a typeface, glass, grain, motion — is
  /// read no more.
  static Appearance fromJson(Object? json) {
    if (json is! Map) return const Appearance();
    return Appearance(
      scale: switch (json['scale']) {
        final num scale when scales.contains(scale.toDouble()) =>
          scale.toDouble(),
        _ => const Appearance().scale,
      },
    );
  }

  @override
  bool operator ==(Object other) => other is Appearance && other.scale == scale;

  @override
  int get hashCode => scale.hashCode;
}

/// The appearance chosen, saved as it changes.
class AppearanceController extends PreferenceNotifier<Appearance> {
  @override
  String get key => 'appearance';

  @override
  Appearance decode(Object? saved) => Appearance.fromJson(saved);

  @override
  Object? encode(Appearance appearance) =>
      appearance == const Appearance() ? null : appearance.toJson();

  void update(Appearance Function(Appearance appearance) change) {
    final changed = change(state);
    if (changed != state) save(changed);
  }

  void reset() => update((_) => const Appearance());
}

final appearanceProvider = NotifierProvider<AppearanceController, Appearance>(
  AppearanceController.new,
);

// ------------------------------------------------------------------ colour

/// The contrast between two colours as WCAG measures it, from 1 to 21.
double contrastBetween(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// [colour], made lighter or darker as it needs to be until it stands out
/// against [background] by at least [contrast], its hue kept.
Color readableOn(Color colour, Color background, {double contrast = 3}) {
  if (contrastBetween(colour, background) >= contrast) return colour;
  final hsl = HSLColor.fromColor(colour);
  final towardsLight = background.computeLuminance() < 0.5;
  var lightness = hsl.lightness;
  for (var step = 0; step < 40; step++) {
    lightness = (lightness + (towardsLight ? 0.025 : -0.025)).clamp(0.0, 1.0);
    final adjusted = hsl.withLightness(lightness).toColor();
    if (contrastBetween(adjusted, background) >= contrast) return adjusted;
  }
  return towardsLight ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
}
