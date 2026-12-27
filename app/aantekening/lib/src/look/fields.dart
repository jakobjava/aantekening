/// Where something is typed: the line that finds or names things, and
/// fields that are drawn by what they lie on.
library;

import 'package:flutter/material.dart';

import 'palette.dart';
import 'tones.dart';

/// A field with nothing round it, set in whatever it lies on.
const InputDecoration bareField = InputDecoration(
  isCollapsed: true,
  // None of the theme's either: its words begin where those beneath do.
  contentPadding: EdgeInsets.zero,
  filled: false,
  border: InputBorder.none,
);

/// The line typed into (grondwet 6.4): words of 17 and a caret that stands
/// still. In a page it is a field; in a panel, [bare], it lies along the top
/// with a hairline under it. What it is for, [label], is said in dim words
/// that go with the first letter.
class TypeLine extends StatelessWidget {
  const TypeLine({
    required this.label,
    this.controller,
    this.focusNode,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.leading,
    this.trailing,
    this.action,
    this.padding = 10,
    this.bare = false,
    super.key,
  });

  /// What it is for.
  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Before its words: an icon.
  final Widget? leading;

  /// At its right end: how many it found, say.
  final Widget? trailing;

  /// What the Enter key of a keyboard on the screen says it does.
  final TextInputAction? action;

  /// How far in its words begin: a page's margin, where the band runs from
  /// edge to edge.
  final double padding;

  /// Whether it lies along the top of a panel.
  final bool bare;

  static const double height = 38;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(
      minHeight: context.tones.touched ? Sizes.touch : height,
    ),
    decoration: bare
        ? BoxDecoration(
            border: Border(bottom: BorderSide(color: context.tones.line)),
          )
        : BoxDecoration(
            color: context.tones.control,
            border: Border.all(color: context.tones.frame),
            borderRadius: Corners.row,
          ),
    padding: EdgeInsets.symmetric(horizontal: padding),
    child: Row(
      children: <Widget>[
        if (leading case final leading?) ...<Widget>[
          leading,
          const SizedBox(width: 11),
        ],
        Expanded(
          child: Semantics(
            label: label,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              // What was typed before it had the keyboard is gone on with, not
              // typed over.
              selectAllOnFocus: false,
              textInputAction: action,
              cursorWidth: 1.5,
              style: const TextStyle(
                fontSize: Lettering.line,
                height: Lettering.lineHeight,
                fontFeatures: Lettering.lining,
              ),
              decoration: bareField.copyWith(
                hintText: label,
                hintStyle: TextStyle(
                  color: context.tones.faint,
                  fontWeight: FontWeight.w400,
                ),
              ),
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

/// A field for code, as many lines as it needs between [minLines] and
/// [maxLines]: what is typed in it is in the Mono.
class CodeField extends StatelessWidget {
  const CodeField({
    required this.controller,
    this.focusNode,
    this.autofocus = false,
    this.minLines = 3,
    this.maxLines,
    this.hint,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final int minLines;
  final int? maxLines;

  /// An example of what goes in it.
  final String? hint;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    autofocus: autofocus,
    minLines: minLines,
    maxLines: maxLines,
    keyboardType: TextInputType.multiline,
    cursorWidth: 1.5,
    style: const TextStyle(
      fontFamily: Lettering.mono,
      fontSize: Lettering.code,
      height: 20 / Lettering.code,
    ),
    decoration: InputDecoration(
      hintText: hint,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    ),
    onChanged: onChanged,
  );
}
