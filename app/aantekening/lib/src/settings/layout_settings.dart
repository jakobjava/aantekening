/// How the window is laid out: the page, and what floats over it.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/page_minimap.dart';
import '../look/controls.dart';
import '../look/floating_pane.dart';
import '../look/palette.dart';
import 'settings_view.dart';

/// The layout page of the settings.
class LayoutSettings extends ConsumerWidget {
  const LayoutSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preview = ref.watch(minimapProvider);
    final moved = <Pane>[
      for (final pane in Pane.values)
        if (ref.watch(panePlacementProvider(pane)) case (:final at, :final size)
            when at != null || size != null)
          pane,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SettingsSection(
          title: 'Page',
          children: <Widget>[
            CheckRow(
              title: 'Page preview',
              description:
                  'The whole page drawn small beside it, in place of its '
                  'scrollbar.',
              value: preview,
              onChanged: (_) => ref.read(minimapProvider.notifier).toggle(),
            ),
          ],
        ),
        SettingsSection(
          title: 'Panes',
          description:
              'The menu, the notebooks, the search and the rest float over the '
              'page: each is moved by its top and sized by its edges, and '
              'stays where it is left. A double-click on its top edge puts '
              'it back.',
          children: <Widget>[
            if (moved.isEmpty)
              const SettingBlock(
                child: Text(
                  'All of them are where they go by themselves.',
                  style: Lettering.aside,
                ),
              )
            else ...<Widget>[
              for (final pane in moved) _PaneRow(pane),
              if (moved.length > 1)
                SettingBlock(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () => resetPanes(ref),
                      child: const Text('Put them all back'),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ],
    );
  }
}

/// A pane that was moved or sized, and putting it back.
class _PaneRow extends ConsumerWidget {
  const _PaneRow(this.pane);

  final Pane pane;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placement = ref.watch(panePlacementProvider(pane));
    final said = switch (placement) {
      (at: _, size: null) => 'moved',
      (at: null, size: _) => 'sized',
      _ => 'moved and sized',
    };
    return SettingRow(
      label: pane.label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: Text(
              said,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Lettering.aside,
            ),
          ),
          const SizedBox(width: 8),
          SmallButton(
            'Put back',
            onPressed: ref.read(panePlacementProvider(pane).notifier).reset,
          ),
        ],
      ),
    );
  }
}
