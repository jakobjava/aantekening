/// The parts the interface is built from, the same wherever they are used:
/// headings, rows to pick from, labels, shortcuts, and what is said while
/// something is worked on.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'buttons.dart';
import 'chalk.dart';
import 'thing_icons.dart';
import 'tones.dart';

export 'buttons.dart';
export 'choices.dart';

/// A heading over a part of a page: small capitals over a hairline across
/// the whole column, and at the right [aside], what is worth knowing at a
/// glance — a count, an age — or [trailing], what can be done there.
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
              Expanded(child: SmallCaps(title)),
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
      const SizedBox(height: 2),
      const Divider(height: 1),
      const SizedBox(height: 9),
    ],
  );
}

/// The words of a heading: all in small capitals, letterspaced.
class SmallCaps extends StatelessWidget {
  const SmallCaps(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Lettering.heading,
    ),
  );
}

/// The heading of a pane, over a hairline from edge to edge, with a button
/// for its main command: making something new, unless it says otherwise.
class PaneHeader extends StatelessWidget {
  const PaneHeader({
    required this.title,
    this.action = 'New',
    this.actionTooltip,
    this.onAction,
    this.trailing,
    super.key,
  });

  final String title;

  /// The command's name, on its button.
  final String action;
  final String? actionTooltip;

  /// Carries out the command, or null while it has nothing to act on. Without
  /// one, and without [trailing], the header has no button.
  final VoidCallback? onAction;

  /// In place of the button.
  final Widget? trailing;

  /// How tall it is, its hairline included.
  static const double height = 40;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: const EdgeInsets.only(left: Sizes.panelPadding, right: 8),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.tones.line)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) => Row(
        children: <Widget>[
          Expanded(child: SmallCaps(title)),
          // In a pane too narrow for them the buttons are scrolled along,
          // the last in view.
          if (trailing case final trailing?)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: trailing,
              ),
            )
          else if (onAction != null || actionTooltip != null)
            SmallButton(action, tooltip: actionTooltip, onPressed: onAction),
        ],
      ),
    ),
  );
}

/// The keys a pane answers to, along its foot: [children] across a strip
/// with a line above it.
class KeyStrip extends StatelessWidget {
  const KeyStrip({
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
    this.spacing = 16,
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
/// says: it is set in italics (grondwet 6.5).
bool opensMore(String label) => label.endsWith('…');

/// A shortcut, as it is typed — "Ctrl+Shift+P" — quietly, beside what it
/// does.
class KeyHint extends StatelessWidget {
  const KeyHint(this.keys, {this.color, this.overflow, super.key});

  final String keys;
  final Color? color;

  /// How it ends where there is no room for all of it.
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) => Text(
    keys,
    maxLines: 1,
    softWrap: false,
    overflow: overflow,
    style: TextStyle(
      fontSize: Lettering.small,
      height: Lettering.smallHeight,
      fontFeatures: Lettering.lining,
      color: color ?? context.tones.muted,
    ),
  );
}

/// A row to pick: a notebook, a page, something found, a setting's page.
///
/// Everything listed to be picked from is one of these, so every list looks
/// and answers alike: a raised band behind the one picked, under the pointer
/// or with the keyboard on it, and the text as it was.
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
    this.padding = const EdgeInsets.symmetric(horizontal: Sizes.panelBand),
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
  static const double twoLines = 54;

  @override
  State<RowTile> createState() => _RowTileState();
}

class _RowTileState extends State<RowTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return Material(
      color: widget.selected || _focused ? tones.lift : Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        hoverColor: tones.veil,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: tones.touched ? Sizes.touch : Sizes.row,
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
                          fontSize: Lettering.body,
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
                            fontSize: Lettering.small,
                            height: Lettering.smallHeight,
                            color: tones.muted,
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

/// How far some work has got, from 0 to 1: a hairline, and over it a line of
/// 2 as far as it is.
class Progress extends StatelessWidget {
  const Progress(this.value, {super.key});

  final double value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Working',
    value: '${(value.clamp(0.0, 1.0) * 100).round()} %',
    child: SizedBox(
      height: 2,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: <Widget>[
          const Divider(height: 1),
          FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0),
            child: ColoredBox(
              color: context.tones.text,
              child: const SizedBox(height: 2, width: double.infinity),
            ),
          ),
        ],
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
              style: TextStyle(
                fontSize: Lettering.body,
                fontStyle: FontStyle.italic,
                color: tones.text,
              ),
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
  const Loading({this.what = 'opening', super.key});

  /// What is going on: *opening*, *reading the page*.
  final String what;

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
  Widget build(BuildContext context) =>
      Center(child: _long ? Working(widget.what) : null);
}

/// A note set apart: [child] between hairline rules, on its [fill] if it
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
      color: fill,
      border: Border.symmetric(
        horizontal: BorderSide(color: context.tones.line),
      ),
    ),
    child: DefaultTextStyle.merge(
      style: TextStyle(color: colour),
      child: child,
    ),
  );
}
