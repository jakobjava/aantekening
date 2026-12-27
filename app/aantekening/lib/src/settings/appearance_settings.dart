/// How the window looks: one look (ADR 68), of which its size is there to
/// choose, where the bar and the layer are (ADR 70), and what floats over the
/// page.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/page_minimap.dart';
import '../layer/bar_choices.dart';
import '../layer/key_tips.dart';
import '../look/appearance.dart';
import '../look/floating_pane.dart';
import '../look/palette.dart';
import 'setting_rows.dart';

/// The appearance page of the settings. A change shows at once, the
/// settings themselves included.
class AppearanceSettings extends ConsumerWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          children: <Widget>[
            ChoiceRow<BarSide>(
              label: 'Bar',
              about: 'The menu opens from the same side',
              choices: BarSide.values,
              selected: ref.watch(barSideProvider),
              labelOf: (side) => side.label,
              sightOf: _BarSight.new,
              onSelected: ref.read(barSideProvider.notifier).choose,
            ),
            ChoiceRow<PageGives>(
              label: 'Page',
              about: 'As the menu opens beside it',
              choices: PageGives.values,
              selected: ref.watch(pageGivesProvider),
              labelOf: (gives) => gives.label,
              onSelected: ref.read(pageGivesProvider.notifier).choose,
            ),
            ChoiceRow<KeyTips>(
              label: 'Key tips',
              about: 'The keys, named beside what they do',
              choices: KeyTips.values,
              selected: ref.watch(keyTipsProvider),
              labelOf: (tips) => tips.label,
              onSelected: ref.read(keyTipsProvider.notifier).choose,
            ),
            ChoiceRow<double>(
              label: 'Size',
              about: 'Of everything, the page included',
              choices: Appearance.scales,
              selected: ref.watch(appearanceProvider).scale,
              labelOf: (scale) => '${(scale * 100).round()} %',
              onSelected: (scale) => ref
                  .read(appearanceProvider.notifier)
                  .update((appearance) => appearance.copyWith(scale: scale)),
            ),
            SwitchRow(
              label: 'Page preview',
              about:
                  'The whole page drawn small beside it, in place of its '
                  'scrollbar',
              value: ref.watch(minimapProvider),
              onChanged: (_) => ref.read(minimapProvider.notifier).toggle(),
            ),
          ],
        ),
        SettingsSection(
          title: 'Panes over the page',
          description:
              'The plotter and the rest are moved by their top and sized by '
              'their edges, and stay where they are left. A double-click on '
              'the top edge of one puts it back.',
          children: <Widget>[
            if (moved.isEmpty)
              const SettingBlock(
                child: Text(
                  'All of them are where they go by themselves.',
                  style: Lettering.aside,
                ),
              ),
            for (final pane in moved) _PaneRow(pane),
            if (moved.length > 1)
              SettingButtons(<Widget>[
                SettingButton(
                  'Put them all back',
                  onPressed: () => resetPanes(ref),
                ),
              ]),
          ],
        ),
      ],
    );
  }
}

/// The window drawn small, the bar at [side] of the page.
class _BarSight extends StatelessWidget {
  const _BarSight(this.side);

  final BarSide side;

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 18,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Palette.dim,
      borderRadius: BorderRadius.circular(3),
    ),
    child: Align(
      alignment: switch (side) {
        BarSide.top => Alignment.bottomCenter,
        BarSide.bottom => Alignment.topCenter,
        BarSide.left => Alignment.centerRight,
        BarSide.right => Alignment.centerLeft,
      },
      child: FractionallySizedBox(
        widthFactor: side.upright ? 0.74 : 1,
        heightFactor: side.upright ? 1 : 0.7,
        child: const ColoredBox(color: PaperPalette.paper),
      ),
    ),
  );
}

/// A pane that was moved or sized, and putting it back.
class _PaneRow extends ConsumerWidget {
  const _PaneRow(this.pane);

  final Pane pane;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ActionRow(
    label: pane.label,
    said: switch (ref.watch(panePlacementProvider(pane))) {
      (at: _, size: null) => 'moved',
      (at: null, size: _) => 'sized',
      _ => 'moved and sized',
    },
    action: 'Put back',
    onPressed: ref.read(panePlacementProvider(pane).notifier).reset,
  );
}
