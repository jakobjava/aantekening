/// The parts the interface is built from, the same wherever they are used:
/// headings, rows to pick from, labels, shortcuts, and what is said while
/// something is worked on.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'band.dart';
import 'buttons.dart';
import 'here.dart';
import 'marks.dart';
import 'palette.dart';
import 'panel.dart';
import 'thing_icons.dart';
import 'tones.dart';

export 'buttons.dart';
export 'choices.dart';
export 'drop_down.dart';

/// A heading over a part of a page: bold, and at the right [aside], what is
/// worth knowing at a glance — a count, an age — or [trailing], what can be
/// done there.
class Heading extends StatelessWidget {
  const Heading(this.title, {this.aside = '', this.trailing, super.key});

  final String title;
  final String aside;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 24),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: <Widget>[
              Expanded(child: HeadingWords(title)),
              if (aside.isNotEmpty) ...<Widget>[
                const SizedBox(width: 12),
                // The heading keeps the greater part of a narrow column.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.45,
                  ),
                  child: Text(
                    aside,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Lettering.aside,
                  ),
                ),
              ],
              ?trailing,
            ],
          ),
        ),
      ),
      const SizedBox(height: 4),
    ],
  );
}

/// The words of a heading.
class HeadingWords extends StatelessWidget {
  const HeadingWords(this.text, {this.lines = 1, super.key});

  final String text;

  /// How many lines it may take.
  final int lines;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      style: Lettering.heading.copyWith(fontSize: context.tones.body),
    ),
  );
}

/// The head of a pane, a panel or a dialog, all alike: its name, over a
/// hairline from edge to edge, what it is about said quietly beside it, and
/// at the right what can be done there, the keys it answers to, and a cross
/// to close it.
class PaneHeader extends StatelessWidget {
  const PaneHeader({
    required this.title,
    this.about,
    this.trailing = const <Widget>[],
    this.keys = const <String>[],
    this.onClose,
    this.closeTooltip = 'Close  (Esc)',
    this.lines = 1,
    super.key,
  });

  final String title;

  /// What it is of: the page its tags are, say.
  final String? about;
  final List<Widget> trailing;

  /// The keys it answers to, each as "Esc  close"; the last of them go where
  /// there is no room for all.
  final List<String> keys;
  final VoidCallback? onClose;
  final String closeTooltip;

  /// How many lines its name may take: a question's.
  final int lines;

  /// How tall it is with a name of one line, its hairline included.
  static const double height = Sizes.head;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: height),
    // A button ends where the name begins, from its own side.
    padding: EdgeInsets.fromLTRB(
      Sizes.panelPadding,
      4,
      trailing.isEmpty && onClose == null ? Sizes.panelPadding : 8,
      4,
    ),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.tones.line)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) => Row(
        children: <Widget>[
          if (about case final about?) ...<Widget>[
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
              child: HeadingWords(title, lines: lines),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                about,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Lettering.aside,
              ),
            ),
          ] else
            Expanded(child: HeadingWords(title, lines: lines)),
          if (keys.isNotEmpty) ...<Widget>[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
              child: KeyHints(keys, alignment: Alignment.centerRight),
            ),
            if (onClose != null) const SizedBox(width: 6),
          ],
          // In a pane too narrow for them the buttons are scrolled along,
          // the last in view.
          if (trailing.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.7),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(mainAxisSize: MainAxisSize.min, children: trailing),
              ),
            ),
          if (onClose case final onClose?)
            MarkButton(
              MarkShape.close,
              tooltip: closeTooltip,
              onPressed: onClose,
            ),
        ],
      ),
    ),
  );
}

/// The keys something answers to, in one line, each as "Esc  close": those
/// there is no room for left out, the last first.
class KeyHints extends StatelessWidget {
  const KeyHints(this.keys, {this.alignment = Alignment.centerLeft, super.key});

  final List<String> keys;
  final Alignment alignment;

  /// Between one and the next.
  static const double apart = 16;

  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    widthFactor: 1,
    heightFactor: 1,
    child: ClipRect(
      child: SizedBox(
        // One line of them: the rest wrap out of sight.
        height:
            MediaQuery.textScalerOf(context).scale(Lettering.small) *
            Lettering.smallHeight,
        child: Wrap(
          alignment: alignment == Alignment.centerRight
              ? WrapAlignment.end
              : WrapAlignment.start,
          spacing: apart,
          clipBehavior: Clip.hardEdge,
          children: <Widget>[for (final key in keys) KeyHint(key)],
        ),
      ),
    ),
  );
}

/// The keys a pane answers to, along its foot: [children] across a strip
/// with a line above it.
class KeyStrip extends StatelessWidget {
  const KeyStrip({
    required this.children,
    this.padding = const EdgeInsets.symmetric(
      horizontal: Sizes.panelPadding,
      vertical: 7,
    ),
    this.spacing = KeyHints.apart,
    this.runSpacing = 0,
    super.key,
  });

  final List<Widget> children;
  final EdgeInsets padding;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.tones.line)),
    ),
    child: Padding(
      padding: padding,
      child: Wrap(spacing: spacing, runSpacing: runSpacing, children: children),
    ),
  );
}

/// Whether what is called [label] opens something further, as its name then
/// says (grondwet 6.5).
bool opensMore(String label) => label.endsWith('…');

/// A shortcut, as it is typed — "Ctrl+Shift+P" — quietly, beside what it
/// does. With what it does after it, two spaces on — "Esc  close" — the key
/// is in the text's colour, and what it does quiet: so keys are written
/// wherever some are named.
class KeyHint extends StatelessWidget {
  const KeyHint(this.keys, {this.color, this.overflow, super.key});

  final String keys;
  final Color? color;

  /// How it ends where there is no room for all of it.
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final key = keys.indexOf('  ');
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          if (key > 0)
            TextSpan(
              text: keys.substring(0, key),
              style: const TextStyle(color: Palette.text),
            ),
          TextSpan(text: key > 0 ? keys.substring(key) : keys),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      overflow: overflow,
      style: Lettering.label(color: color ?? Palette.quiet),
    );
  }
}

/// A row to pick: a notebook, a page, something found, a setting's page.
///
/// Everything listed to be picked from is one of these, so every list looks
/// and answers alike: a band behind the one picked or under the pointer, and
/// the text as it was.
class RowTile extends StatefulWidget {
  const RowTile({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.selected = false,
    this.onTap,
    this.titleStyle,
    this.subtitleLines = 1,
    this.padding = const EdgeInsets.symmetric(horizontal: Sizes.band),
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final bool selected;
  final VoidCallback? onTap;

  /// Merged into the title's style.
  final TextStyle? titleStyle;
  final int subtitleLines;
  final EdgeInsetsGeometry padding;
  final FocusNode? focusNode;
  final bool autofocus;

  /// How tall a row with a second line under its first is: the two, and a
  /// little to the next.
  static const double twoLines = 46;

  @override
  State<RowTile> createState() => _RowTileState();
}

class _RowTileState extends State<RowTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return Material(
      color: widget.selected || _focused
          ? context.hereBand
          : Colors.transparent,
      borderRadius: Corners.row,
      child: InkWell(
        borderRadius: Corners.row,
        onTap: widget.onTap,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        hoverColor: OnCursorBand.of(context) ? context.hereBand : tones.veil,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: tones.touched ? Sizes.touchRow : Sizes.row,
          ),
          child: Padding(
            padding: widget.padding,
            child: Row(
              children: <Widget>[
                if (widget.leading case final leading?) ...<Widget>[
                  leading,
                  // An icon has its own room beside it.
                  if (leading is! ThingIcon) const SizedBox(width: 8),
                ],
                Expanded(
                  child: Flex(
                    direction: Axis.vertical,
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    // A glyph from another font, taller than the line — a
                    // circled figure — is cut, rather than the row grown
                    // past its place in a list.
                    clipBehavior: Clip.hardEdge,
                    children: <Widget>[
                      DefaultTextStyle.merge(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: tones.body,
                          height: Lettering.bodyHeight,
                          color: tones.text,
                        ).merge(widget.titleStyle),
                        child: widget.title,
                      ),
                      if (widget.subtitle case final subtitle?)
                        DefaultTextStyle.merge(
                          maxLines: widget.subtitleLines,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: tones.small,
                            height: Lettering.smallHeight,
                            color: widget.selected || _focused
                                ? tones.text
                                : tones.muted,
                          ),
                          child: subtitle,
                        ),
                    ],
                  ),
                ),
                if (widget.trailing case final trailing?) ...<Widget>[
                  const SizedBox(width: 8),
                  trailing,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How far some work has got, from 0 to 1: a line of 3, in colour as far as it is.
class Progress extends StatelessWidget {
  const Progress(this.value, {super.key});

  final double value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Working',
    value: '${(value.clamp(0.0, 1.0) * 100).round()} %',
    child: SizedBox(
      height: 3,
      child: ClipRRect(
        borderRadius: Corners.mark,
        child: ColoredBox(
          color: context.tones.line,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value.clamp(0.0, 1.0),
            child: ColoredBox(color: context.here),
          ),
        ),
      ),
    ),
  );
}

/// What is being worked on, in words — *moving the notes …* — where how far
/// it has got is not known: nothing turns or runs meanwhile.
class Working extends StatelessWidget {
  const Working(this.what, {super.key});

  final String what;

  @override
  Widget build(BuildContext context) => Text(
    '$what …',
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Lettering.aside,
  );
}

/// A message filling a pane or a page: that it is empty, or what went
/// wrong.
class EmptyMessage extends StatelessWidget {
  const EmptyMessage(
    this.message, {
    this.detail,
    this.actions = const <Widget>[],
    super.key,
  });

  final String message;

  /// Said beneath, more quietly: what to do about it, or the error itself.
  final String? detail;

  /// What can be done about it, beneath it all.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: tones.body, color: tones.muted),
            ),
            if (detail case final detail?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: SelectableText(
                  detail,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: Lettering.small,
                    height: Lettering.smallHeight,
                    color: tones.muted,
                  ),
                ),
              ),
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Where something is being opened: nothing at first, and if it takes a
/// while, that it does, in words. What is there at once is not announced.
class Loading extends StatefulWidget {
  const Loading({this.what = 'opening', this.floats = false, super.key});

  /// What is going on: *opening*, *reading the page*.
  final String what;

  /// Whether it is said over something else that is in view meanwhile.
  final bool floats;

  @override
  State<Loading> createState() => _LoadingState();
}

class _LoadingState extends State<Loading> {
  /// How long before it is said.
  static const Duration _patience = Duration(milliseconds: 300);

  late final Timer _wait;
  bool _long = false;

  @override
  void initState() {
    super.initState();
    _wait = Timer(_patience, () => setState(() => _long = true));
  }

  @override
  void dispose() {
    _wait.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_long) return const SizedBox.shrink();
    final said = Working(widget.what);
    return Center(
      child: widget.floats
          ? Panel(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: said,
              ),
            )
          : said,
    );
  }
}

/// A note set apart: [child] on a ground of its own, or on its [fill] if it
/// has one, [colour] being what it is about — a quotation, what a summary
/// comes to, where a line of an answer comes from. Its words take the
/// colour; nothing runs down its side.
class Callout extends StatelessWidget {
  const Callout({
    required this.colour,
    required this.child,
    this.fill,
    this.padding = const EdgeInsets.fromLTRB(14, 10, 14, 10),
    this.margin = EdgeInsets.zero,
    super.key,
  });

  final Color colour;
  final Widget child;

  /// The ground, or none.
  final Color? fill;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => Container(
    margin: margin,
    padding: padding,
    decoration: BoxDecoration(
      color: fill ?? context.tones.control,
      borderRadius: Corners.row,
    ),
    child: DefaultTextStyle.merge(
      style: TextStyle(color: colour),
      child: child,
    ),
  );
}
