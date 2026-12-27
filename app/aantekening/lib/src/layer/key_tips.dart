/// Whether the keys are named beside what they do: only when asked for, unless
/// the person wants them always.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/band.dart';
import '../look/controls.dart';
import '../look/palette.dart';
import '../modes/mode_keys.dart';
import '../preferences.dart';

/// When the keys are named.
enum KeyTips {
  asked('With ?'),
  always('Always');

  const KeyTips(this.label);

  final String label;
}

/// When this person wants the keys named, remembered between sessions.
class KeyTipsChoice extends EnumPreference<KeyTips> {
  @override
  String get key => 'layer.tips';

  @override
  List<KeyTips> get values => KeyTips.values;

  @override
  KeyTips get initial => KeyTips.asked;

  void choose(KeyTips tips) => save(tips);
}

final keyTipsProvider = NotifierProvider<KeyTipsChoice, KeyTips>(
  KeyTipsChoice.new,
);

/// Says to what is in the layer whether to name the keys just now.
class TipsShown extends InheritedWidget {
  const TipsShown({required this.shown, required super.child, super.key});

  final bool shown;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TipsShown>()?.shown ?? false;

  @override
  bool updateShouldNotify(TipsShown old) => shown != old.shown;
}

/// Whether the keys are named just now, as the menu says it.
class TipsSaid extends StatelessWidget {
  const TipsSaid({super.key});

  @override
  Widget build(BuildContext context) =>
      Text(TipsShown.of(context) ? 'on' : 'off', style: context.aside);
}

/// A key, drawn as a cap: in blue, or greyed with what it does.
class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {this.enabled = true, super.key});

  /// The key, as [ModeKey.of] names it.
  final String label;
  final bool enabled;

  /// Keys whose names are long, as their caps are printed — in words, as
  /// not every typeface has the arrows and symbols printed on some.
  static const Map<String, String> _shown = <String, String>{
    ModeKey.delete: 'Del',
    ModeKey.backspace: 'Bksp',
  };

  /// [label] as it is written.
  static String nameOf(String label) => _shown[label] ?? label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 21),
    height: 21,
    padding: const EdgeInsets.symmetric(horizontal: 5),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Palette.raised,
      border: Border.all(color: Palette.edge),
      borderRadius: Corners.tab,
    ),
    child: Text(
      nameOf(label),
      maxLines: 1,
      softWrap: false,
      style: Lettering.label(color: enabled ? Palette.blueWords : Palette.dim),
    ),
  );
}

/// The keys that work wherever one is in the layer, along its foot.
class TipsFoot extends StatelessWidget {
  const TipsFoot(this.tips, {super.key});

  /// Each a key, two spaces, and what it does.
  final List<String> tips;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 9),
    child: Wrap(
      spacing: 16,
      runSpacing: 3,
      children: <Widget>[for (final tip in tips) KeyHint(tip)],
    ),
  );
}
