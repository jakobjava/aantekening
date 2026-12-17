/// How the interface looks: the chalk look, which has one thing to choose,
/// its size (ADR 61).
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
    final controller = ref.read(appearanceProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SettingsSection(
          title: 'Size',
          description:
              'The app is set as the desktop is: the board of the sway '
              'config, Libertinus, square and still. Pages stay white paper.',
          children: <Widget>[
            SettingRow(
              label: 'Size',
              description: 'Of everything, the page included',
              child: ChoiceRow<double>(
                choices: Appearance.scales,
                selected: appearance.scale,
                labelOf: (scale) => '${(scale * 100).round()} %',
                onSelected: (scale) => controller.update(
                  (appearance) => appearance.copyWith(scale: scale),
                ),
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: appearance == const Appearance()
                ? null
                : controller.reset,
            child: const Text('Back to how it started'),
          ),
        ),
      ],
    );
  }
}
