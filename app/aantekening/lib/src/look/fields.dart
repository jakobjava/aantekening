/// Where something is typed: the line that finds or names things, and
/// fields that are drawn by what they lie on.
library;

import 'package:flutter/material.dart';

import 'chalk.dart';
import 'tones.dart';

/// A field with nothing round it, set in whatever it lies on.
const InputDecoration bareField = InputDecoration(
  isCollapsed: true,
  filled: false,
  border: InputBorder.none,
);

/// The line typed into (grondwet 6.4): a raised band with words of 24 and a
/// caret that stands still. It says nothing itself: what it is for is said by
/// the heading over it, and to a screen reader by [label].
class TypeLine extends StatelessWidget {
  const TypeLine({
    required this.label,
    this.controller,
    this.focusNode,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.trailing,
    this.action,
    this.padding = Sizes.panelBand,
    super.key,
  });

  /// What it is for.
  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// At its right end: how many it found, say.
  final Widget? trailing;

  /// What the Enter key of a keyboard on the screen says it does.
  final TextInputAction? action;

  /// How far in its words begin: a page's margin, where the band runs from
  /// edge to edge.
  final double padding;

  static const double height = 40;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(
      minHeight: context.tones.touched ? Sizes.touch : height,
    ),
    color: context.tones.lift,
    padding: EdgeInsets.symmetric(horizontal: padding),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Semantics(
            label: label,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              textInputAction: action,
              cursorWidth: 1.5,
              style: const TextStyle(
                fontSize: Lettering.line,
                height: 36 / Lettering.line,
                fontFeatures: Lettering.lining,
              ),
              decoration: bareField,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
            ),
          ),
        ),
        if (trailing case final trailing?) ...<Widget>[
          const SizedBox(width: 12),
          trailing,
        ],
      ],
    ),
  );
}
