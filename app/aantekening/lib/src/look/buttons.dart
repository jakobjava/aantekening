/// The buttons of the interface, and the tabs a view is shown by.
library;

import 'package:flutter/material.dart';

import 'marks.dart';
import 'motion.dart' show moving;
import 'palette.dart';
import 'tones.dart';

/// The least a button here is high: more for a finger than for a pointer.
double _leastHeight(BuildContext context) =>
    context.tones.touched ? Sizes.touch : Sizes.click;

/// [child] with a label over it that says [message], if there is one: its
/// first line in running text, the rest smaller (grondwet 6.6).
Widget withTooltip(String? message, Widget child) {
  if (message == null || message.isEmpty) return child;
  final end = message.indexOf('\n');
  return Tooltip(
    richMessage: TextSpan(
      text: end < 0 ? message : message.substring(0, end),
      style: const TextStyle(
        fontFamily: Lettering.sans,
        fontSize: Lettering.body,
        height: Lettering.bodyHeight,
        leadingDistribution: Lettering.even,
        fontFeatures: Lettering.lining,
        color: Palette.text,
      ),
      children: <InlineSpan>[
        if (end >= 0)
          TextSpan(
            text: message.substring(end),
            style: const TextStyle(
              fontSize: Lettering.small,
              height: Lettering.smallHeight,
              color: Palette.quiet,
            ),
          ),
      ],
    ),
    child: child,
  );
}

/// A square button showing a [Mark]: closing a tab, adding a notebook,
/// stepping through what was found.
class MarkButton extends StatelessWidget {
  const MarkButton(
    this.shape, {
    required this.tooltip,
    required this.onPressed,
    this.size = Sizes.click,
    this.markSize = 12,
    this.selected = false,
    super.key,
  });

  final MarkShape shape;
  final String tooltip;
  final VoidCallback? onPressed;

  /// How large it is for a pointer; for a finger never under [Sizes.touch].
  final double size;
  final double markSize;

  /// Whether what it turns on is on, shown as the row picked is.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final size = context.tones.touched && this.size < Sizes.touch
        ? Sizes.touch
        : this.size;
    return withTooltip(
      tooltip,
      SizedBox.square(
        dimension: size,
        child: IconButton(
          onPressed: onPressed,
          style: IconButton.styleFrom(
            minimumSize: Size.square(size),
            fixedSize: Size.square(size),
            backgroundColor: selected ? context.tones.selection : null,
          ),
          icon: Mark(shape, size: markSize),
        ),
      ),
    );
  }
}

/// A button without a ground of its own, as in a toolbar: a pane's New, a
/// heading's Clear.
class SmallButton extends StatelessWidget {
  const SmallButton(
    this.label, {
    required this.onPressed,
    this.tooltip,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => withTooltip(
    tooltip,
    TextButton(
      onPressed: onPressed,
      style: bareButton(context),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}

/// How a button with no ground of its own is drawn: raised only while the
/// pointer or the keyboard is on it.
ButtonStyle bareButton(BuildContext context) {
  final tones = context.tones;
  return TextButton.styleFrom(
    minimumSize: Size(0, _leastHeight(context)),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    textStyle: Theme.of(context).textTheme.labelMedium,
    shape: const RoundedRectangleBorder(borderRadius: Corners.tab),
  ).copyWith(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.pressed)
          ? tones.lift
          : states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)
          ? tones.veil
          : Colors.transparent,
    ),
    side: const WidgetStatePropertyAll<BorderSide>(BorderSide.none),
  );
}

/// A button: a way back, something to do — [lit], bright, the main one of
/// its view.
class PillButton extends StatelessWidget {
  const PillButton(
    this.label, {
    required this.onPressed,
    this.lit = false,
    this.leading,
    this.tooltip,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool lit;

  /// A mark before the label: an arrow back, say.
  final Widget? leading;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final words = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (leading case final leading?) ...<Widget>[
          leading,
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
    return withTooltip(
      tooltip,
      lit
          ? FilledButton(onPressed: onPressed, child: words)
          : TextButton(onPressed: onPressed, child: words),
    );
  }
}

/// A tab to show a view by: the one showing on a band in the colour of the
/// text, the others quiet.
class ViewTab extends StatelessWidget {
  const ViewTab(
    this.label, {
    required this.showing,
    required this.onPressed,
    this.tooltip,
    super.key,
  });

  final String label;
  final bool showing;
  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => withTooltip(
    tooltip,
    Semantics(
      selected: showing,
      button: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: Corners.tab,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: _leastHeight(context)),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: TabWords(label, showing: showing),
          ),
        ),
      ),
    ),
  );
}

/// The words of a tab, on a band while it is the one showing.
class TabWords extends StatelessWidget {
  const TabWords(this.label, {required this.showing, super.key});

  final String label;
  final bool showing;

  /// How high the band is.
  static const double height = 24;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: moving(context, Motion.arrive),
    curve: Motion.ease,
    height: height,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: showing ? Palette.picked : Palette.picked.withValues(alpha: 0),
      borderRadius: Corners.tab,
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: Lettering.small,
        height: Lettering.smallHeight,
        color: showing ? Palette.text : Palette.quiet,
      ),
    ),
  );
}

/// A few views side by side, one of them showing.
class TabRow<T> extends StatelessWidget {
  const TabRow({
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.labelOf,
    this.tooltipOf,
    super.key,
  });

  final List<T> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  /// What [choice] is called; its string otherwise.
  final String Function(T choice)? labelOf;

  /// What [choice] means, said while the pointer is on it.
  final String Function(T choice)? tooltipOf;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    // Given less room than its tabs take, it scrolls rather than spilling
    // out of where it is.
    scrollDirection: Axis.horizontal,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final choice in choices)
          ViewTab(
            labelOf?.call(choice) ?? '$choice',
            tooltip: tooltipOf?.call(choice),
            showing: choice == selected,
            onPressed: () {
              if (choice != selected) onSelected(choice);
            },
          ),
      ],
    ),
  );
}
