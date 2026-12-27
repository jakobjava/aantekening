/// How the interface looks: one look (ADR 68), of which its size is there to
/// choose, and where the bar and the layer are (ADR 70).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../layer/bar_choices.dart';
import '../layer/key_tips.dart';
import '../look/appearance.dart';
import '../look/controls.dart';
import 'settings_view.dart';

/// The appearance page of the settings. A change shows at once, the
/// settings themselves included.
class AppearanceSettings extends ConsumerWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    return SettingsSection(
      title: 'Window',
      children: <Widget>[
        SettingRow(
          label: 'Size',
          description: 'Of everything, the page included',
          child: DropDown<double>(
            name: 'Size',
            choices: Appearance.scales,
            selected: appearance.scale,
            labelOf: (scale) => '${(scale * 100).round()} %',
            onSelected: (scale) => ref
                .read(appearanceProvider.notifier)
                .update((appearance) => appearance.copyWith(scale: scale)),
          ),
        ),
        SettingRow(
          label: 'Bar',
          description:
              'The side of the window it is along, and what Space '
              'opens with it',
          child: DropDown<BarSide>(
            name: 'Bar',
            choices: BarSide.values,
            selected: ref.watch(barSideProvider),
            labelOf: (side) => side.label,
            onSelected: ref.read(barSideProvider.notifier).choose,
          ),
        ),
        SettingRow(
          label: 'Page',
          description: 'As the menu opens beside it',
          child: DropDown<PageGives>(
            name: 'Page',
            choices: PageGives.values,
            selected: ref.watch(pageGivesProvider),
            labelOf: (gives) => gives.label,
            onSelected: ref.read(pageGivesProvider.notifier).choose,
          ),
        ),
        SettingRow(
          label: 'Key tips',
          description: 'The keys, named beside what they do',
          child: DropDown<KeyTips>(
            name: 'Key tips',
            choices: KeyTips.values,
            selected: ref.watch(keyTipsProvider),
            labelOf: (tips) => tips.label,
            onSelected: ref.read(keyTipsProvider.notifier).choose,
          ),
        ),
      ],
    );
  }
}
