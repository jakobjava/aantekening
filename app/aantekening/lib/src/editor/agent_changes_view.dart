/// What agents changed on a page, shown on it if asked, and the list of
/// their changes, each to be undone, redone or kept (ADR 59).
library;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart' hide BoxShape;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../files/bin_view.dart' show timeSaid;
import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/marks.dart';
import '../look/motion.dart';
import '../look/panel.dart';
import '../look/tones.dart';
import '../preferences.dart';

/// Whether what agents changed is shown on the page, remembered between
/// sessions.
class AgentOverlayController extends Notifier<bool> {
  static const String _key = 'view.agentChanges';

  @override
  bool build() => ref.preference(_key) == true;

  void toggle() {
    state = !state;
    ref.savePreference(_key, state ? true : null);
  }
}

final agentOverlayProvider = NotifierProvider<AgentOverlayController, bool>(
  AgentOverlayController.new,
);

/// What agents changed in a text box's paragraphs, the same as another
/// that says the same: a box is built again only when they change.
@immutable
final class AgentMarks {
  const AgentMarks._(this.paragraphs);

  /// [paragraphs] as marks, or null if they mark nothing.
  static AgentMarks? of(List<ShownMarks>? paragraphs) =>
      paragraphs == null || paragraphs.every((marks) => marks.isEmpty)
      ? null
      : AgentMarks._(paragraphs);

  final List<ShownMarks> paragraphs;

  @override
  bool operator ==(Object other) =>
      other is AgentMarks && listEquals(other.paragraphs, paragraphs);

  @override
  int get hashCode => Object.hashAll(paragraphs);
}

/// What is drawn of agents' changes on the white paper: green for what
/// they added, red for what they hid, as a red pen (ADR 61).
abstract final class AgentColors {
  static const Color added = PaperChalk.added;
  static const Color hidden = PaperChalk.removed;
}

/// Outlines round the elements agents added, other than text, and dashed
/// ones where those they hid were, over [document]'s page in [view].
class AgentElementsPainter extends CustomPainter {
  AgentElementsPainter({required this.view, required this.document})
    : super(repaint: view);

  final ValueListenable<CanvasViewport> view;
  final PageDocument document;

  @override
  void paint(Canvas canvas, Size size) {
    final viewport = view.value;
    for (final (:element, change: _, :hidden) in document.agentElements) {
      final frame = SelectionFrame.around(<NoteElement>[element]);
      if (frame == null) continue;
      final outline = SelectionHandles.outlineOf(frame, viewport);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = hidden ? AgentColors.hidden : AgentColors.added;
      if (hidden) {
        _dashed(canvas, outline, paint);
      } else {
        canvas.drawPath(SelectionHandles.roundedOutline(outline), paint);
      }
    }
  }

  static void _dashed(Canvas canvas, List<Offset> outline, Paint paint) {
    const dash = 6.0;
    const gap = 4.0;
    for (var i = 0; i < outline.length; i++) {
      final from = outline[i];
      final to = outline[(i + 1) % outline.length];
      final length = (to - from).distance;
      if (length == 0) continue;
      final step = (to - from) / length;
      for (var at = 0.0; at < length; at += dash + gap) {
        final end = (at + dash).clamp(0.0, length);
        canvas.drawLine(from + step * at, from + step * end, paint);
      }
    }
  }

  @override
  bool shouldRepaint(AgentElementsPainter old) =>
      !identical(old.document, document) || old.view != view;
}

/// What change [id] did on [page], in a few words for the list: the text
/// it hid, what it added and hid of other elements.
@visibleForTesting
List<String> describeChange(PageDocument page, String id) {
  final said = <String>[];
  final hidden = <String>[];
  var addedText = false;
  for (final paragraphs in page.agentTextMarks.values) {
    for (final marks in paragraphs) {
      if (marks.added.any((added) => added.change == id)) addedText = true;
      for (final spot in marks.hidden) {
        if (spot.change == id) hidden.add(spot.text.trim());
      }
    }
  }
  if (addedText) said.add('added text');
  for (final text in hidden.where((text) => text.isNotEmpty)) {
    final short = text.length <= 60 ? text : '${text.substring(0, 59)}…';
    said.add('hid “${short.replaceAll('\n', ' ')}”');
  }
  var added = 0;
  var gone = 0;
  for (final (element: _, :change, :hidden) in page.agentElements) {
    if (change != id) continue;
    if (hidden) {
      gone++;
    } else {
      added++;
    }
  }
  if (added > 0) said.add(added == 1 ? 'added an element' : 'added $added');
  if (gone > 0) said.add(gone == 1 ? 'hid an element' : 'hid $gone elements');
  return said;
}

/// Opens the list of what agents changed on the page [controller] shows,
/// over the window. What is done in it is done on the page, and undone
/// with Ctrl+Z as any edit is.
Future<void> showAgentChanges(
  BuildContext context,
  CanvasController controller,
) => showAppDialog<void>(
  context: context,
  builder: (_) => AgentChangesView(controller: controller),
);

/// The list [showAgentChanges] opens.
class AgentChangesView extends StatelessWidget {
  const AgentChangesView({required this.controller, super.key});

  final CanvasController controller;

  void _do(PageDocument Function(PageDocument page) change) =>
      controller.applyDocument(change(controller.document));

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: PanelDialog.bare(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 620),
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final page = controller.document;
              final changes = page.agentChanges.reversed.toList();
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 10, 10),
                    child: Row(
                      children: <Widget>[
                        Text(
                          'Changes by agents',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const Spacer(),
                        SmallButton(
                          'Keep all',
                          tooltip:
                              'Make every change as it is now your own: '
                              'what is undone goes, the rest stays, '
                              'unmarked',
                          onPressed: changes.isEmpty
                              ? null
                              : () =>
                                    _do((page) => page.withAgentChangesLetGo()),
                        ),
                        const SizedBox(width: 8),
                        MarkButton(
                          MarkShape.close,
                          tooltip: 'Close  (Esc)',
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                    child: Text(
                      'An agent never deletes or overwrites anything: what '
                      'it replaced is hidden, and comes back when its change '
                      'is undone.',
                      style: TextStyle(
                        fontSize: Lettering.small,
                        color: tones.muted,
                      ),
                    ),
                  ),
                  Flexible(
                    child: changes.isEmpty
                        ? const SizedBox(
                            height: 120,
                            child: EmptyMessage(
                              'No agent has changed this page.',
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                            children: <Widget>[
                              for (final change in changes)
                                _ChangeRow(
                                  change: change,
                                  said: describeChange(page, change.id),
                                  onSwitch: () => _do(
                                    (page) => page.withAgentChangeSwitched(
                                      change.id,
                                      on: !change.on,
                                    ),
                                  ),
                                  onKeep: () => _do(
                                    (page) =>
                                        page.withAgentChangeLetGo(change.id),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ChangeRow extends StatelessWidget {
  const _ChangeRow({
    required this.change,
    required this.said,
    required this.onSwitch,
    required this.onKeep,
  });

  final AgentChange change;
  final List<String> said;
  final VoidCallback onSwitch;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final why = change.why.isEmpty ? 'A change' : change.why;
    final what = <String>[
      '${change.by}, ${timeSaid(change.at)}',
      if (said.isNotEmpty) said.join(', '),
      if (!change.on) 'undone',
    ].join(' · ');
    return RowTile(
      leading: Container(
        width: 4,
        height: 28,
        decoration: BoxDecoration(
          color: change.on ? Chalk.green : tones.muted,
          borderRadius: BorderRadius.zero,
        ),
      ),
      title: Text(
        why,
        style: change.on
            ? null
            : TextStyle(
                color: tones.muted,
                decoration: TextDecoration.lineThrough,
              ),
      ),
      subtitle: Text(what),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SmallButton(
            change.on ? 'Undo' : 'Redo',
            tooltip: change.on
                ? 'Show the page as it was before this change'
                : 'Make this change again',
            onPressed: onSwitch,
          ),
          SmallButton(
            change.on ? 'Keep' : 'Drop',
            tooltip: change.on
                ? 'Make it yours: what it hid goes, what it added stays, '
                      'unmarked'
                : 'Let it go: what it added goes for good',
            onPressed: onKeep,
          ),
        ],
      ),
    );
  }
}

/// A small note at the top of a page agents changed, while their changes
/// are shown: how many, opening the list of them.
class AgentChangesBadge extends StatelessWidget {
  const AgentChangesBadge({
    required this.count,
    required this.onPressed,
    super.key,
  });

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Panel(
    child: InkWell(
      borderRadius: BorderRadius.zero,
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const DecoratedBox(
              decoration: BoxDecoration(color: Chalk.green),
              child: SizedBox.square(dimension: 8),
            ),
            const SizedBox(width: 8),
            Text(
              count == 1 ? '1 change by an agent' : '$count changes by agents',
              style: const TextStyle(fontSize: Lettering.small),
            ),
          ],
        ),
      ),
    ),
  );
}
