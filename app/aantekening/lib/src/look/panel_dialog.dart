/// A dialog: a panel over the window, laid out as every panel is — its name
/// at the head, what it holds, and at the foot what can be done.
library;

import 'package:flutter/material.dart';

import 'controls.dart';
import 'fields.dart' show TypeLine;
import 'palette.dart';
import 'panel.dart';

/// A dialog on a [Panel]: its [title] at the head, over a hairline, its
/// [content] beneath, and its [actions] at the right of the foot — or, made
/// [PanelDialog.bare], [child] alone, laid out as it lays itself out.
///
/// One that does what is asked as it is asked has no buttons to agree with,
/// only a cross at its head ([onClose]).
class PanelDialog extends StatelessWidget {
  const PanelDialog({
    this.title,
    this.about,
    this.trailing = const <Widget>[],
    this.onClose,
    this.line,
    this.content,
    this.aside,
    this.actions = const <Widget>[],
    this.keys = const <String>[],
    this.width = Sizes.panelWide,
    this.padding = const EdgeInsets.all(Sizes.panelPadding),
    this.fromTop = false,
    super.key,
  }) : child = null;

  const PanelDialog.bare({
    required Widget this.child,
    this.fromTop = false,
    super.key,
  }) : title = null,
       about = null,
       trailing = const <Widget>[],
       onClose = null,
       line = null,
       content = null,
       aside = null,
       actions = const <Widget>[],
       keys = const <String>[],
       width = null,
       padding = EdgeInsets.zero;

  /// What it is, or what it asks.
  final String? title;

  /// What it is about, said quietly beside its name: a page's title.
  final String? about;

  /// At the right of the head.
  final List<Widget> trailing;

  /// Closes it, by a cross at its head.
  final VoidCallback? onClose;

  /// The one line typed into, along the top of what it holds, from edge to
  /// edge: a [TypeLine] made bare.
  final TypeLine? line;
  final Widget? content;

  /// At the left of the foot, across from the [actions].
  final Widget? aside;
  final List<Widget> actions;

  /// The keys it answers to, each as "Esc  close", along a strip at its
  /// foot: of one without [actions].
  final List<String> keys;

  /// How wide it is, where the window is as wide as that.
  final double? width;

  /// Round [content]: rows, which have some of their own, need less.
  final EdgeInsets padding;

  /// Whether its top stays where it is as it grows and shrinks, a little
  /// down the window, as where one goes to a page.
  final bool fromTop;
  final Widget? child;

  /// The narrowest a dialog is.
  static const double minWidth = Sizes.panel;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    final content = this.content;
    final body =
        child ??
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (title != null)
              Semantics(
                namesRoute: true,
                container: true,
                child: PaneHeader(
                  title: title,
                  about: about,
                  trailing: trailing,
                  onClose: onClose,
                  lines: about == null ? 3 : 1,
                ),
              ),
            ?line,
            if (content != null)
              Flexible(
                child: Padding(
                  padding: padding,
                  child: DefaultTextStyle(
                    style: Theme.of(context).textTheme.bodyMedium!,
                    child: content,
                  ),
                ),
              ),
            if (actions.isNotEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  Sizes.panelPadding,
                  content == null ? Sizes.panelPadding : 0,
                  Sizes.panelPadding,
                  Sizes.panelPadding,
                ),
                child: Wrap(
                  alignment: aside == null
                      ? WrapAlignment.end
                      : WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ?aside,
                    if (aside == null)
                      ...actions
                    else
                      Wrap(spacing: 8, runSpacing: 8, children: actions),
                  ],
                ),
              ),
            if (keys.isNotEmpty)
              KeyStrip(
                children: <Widget>[for (final key in keys) KeyHint(key)],
              ),
          ],
        );
    final panel = Panel(child: body);
    return Padding(
      padding: const EdgeInsets.all(24) + MediaQuery.viewInsetsOf(context),
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: fromTop ? Alignment.topCenter : Alignment.center,
          child: Padding(
            // No further down than leaves it room.
            padding: EdgeInsets.only(
              top: fromTop ? constraints.maxHeight * 0.12 : 0,
            ),
            child: width == null
                ? ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: minWidth),
                    child: panel,
                  )
                : SizedBox(width: width, child: panel),
          ),
        ),
      ),
    );
  }
}
