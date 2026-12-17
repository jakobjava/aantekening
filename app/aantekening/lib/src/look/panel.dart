/// What floats over the page — the status line, the guide, the picker, a
/// dialog — is a panel: solid board within a hairline rule, square, with
/// no shadow (ADR 61).
library;

import 'package:flutter/material.dart';

import 'tones.dart';

/// [child] on a panel of the board, within a rule.
class Panel extends StatelessWidget {
  const Panel({required this.child, this.rule = true, super.key});

  final Widget child;

  /// Whether it is set off by a rule round it.
  final bool rule;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tones.glass,
        border: rule ? Border.all(color: tones.glassRim) : null,
      ),
      // What is on it is pressed and set as on any surface.
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// A dialog on a [Panel], laid out as an [AlertDialog] lays one out: its
/// [title] over its [content], with its [actions] along its foot — or, made
/// [PanelDialog.bare], [child] alone, laid out as it lays itself out.
class PanelDialog extends StatelessWidget {
  const PanelDialog({
    this.title,
    this.content,
    this.actions = const <Widget>[],
    this.actionsAlignment = MainAxisAlignment.end,
    super.key,
  }) : child = null;

  const PanelDialog.bare({required Widget this.child, super.key})
    : title = null,
      content = null,
      actions = const <Widget>[],
      actionsAlignment = MainAxisAlignment.end;

  final Widget? title;
  final Widget? content;
  final List<Widget> actions;
  final MainAxisAlignment actionsAlignment;
  final Widget? child;

  /// The narrowest a dialog is.
  static const double minWidth = 320;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dialog = theme.dialogTheme;
    final title = this.title;
    final content = this.content;
    final body =
        child ??
        IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (title != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    24,
                    24,
                    content == null ? 20 : 16,
                  ),
                  child: DefaultTextStyle(
                    style: dialog.titleTextStyle ?? theme.textTheme.titleLarge!,
                    child: Semantics(
                      namesRoute: true,
                      container: true,
                      child: title,
                    ),
                  ),
                ),
              if (content != null)
                Flexible(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      24,
                      title == null ? 20 : 0,
                      24,
                      24,
                    ),
                    child: DefaultTextStyle(
                      style:
                          dialog.contentTextStyle ??
                          theme.textTheme.bodyMedium!,
                      child: content,
                    ),
                  ),
                ),
              if (actions.isNotEmpty)
                Padding(
                  padding:
                      dialog.actionsPadding ??
                      const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: OverflowBar(
                    alignment: actionsAlignment,
                    spacing: 8,
                    overflowAlignment: OverflowBarAlignment.end,
                    children: actions,
                  ),
                ),
            ],
          ),
        );
    return Padding(
      padding:
          (dialog.insetPadding ?? const EdgeInsets.all(24)) +
          MediaQuery.viewInsetsOf(context),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: minWidth),
          child: Panel(child: body),
        ),
      ),
    );
  }
}
