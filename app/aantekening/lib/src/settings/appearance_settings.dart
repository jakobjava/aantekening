/// How the interface looks: one look, of which its size is there to choose
/// (ADR 68).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
      ],
    );
  }
}
