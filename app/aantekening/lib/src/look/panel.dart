/// What floats over the page — the guide, the picker, a dialog — is a
/// panel: solid, with soft corners, an edge and a shadow (ADR 68).
library;

import 'package:flutter/material.dart';

import 'palette.dart';
import 'tones.dart';

/// [child] on a panel.
class Panel extends StatelessWidget {
  const Panel({required this.child, this.rule = true, super.key});

  final Widget child;

  /// Whether it floats, set off by an edge and a shadow; without, it fills
  /// its place in the window.
  final bool rule;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: rule ? tones.glass : tones.base,
        borderRadius: rule ? Corners.float : null,
        border: rule ? Border.all(color: tones.frame) : null,
        boxShadow: rule ? Shadows.float : null,
      ),
      // What is on it is pressed and set as on any surface, and kept within
      // its corners.
      child: ClipRRect(
        borderRadius: rule ? Corners.float : BorderRadius.zero,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}
