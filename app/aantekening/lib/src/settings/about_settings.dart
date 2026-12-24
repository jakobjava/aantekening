/// What the app is, and whose work it is set in.
library;

import 'package:flutter/material.dart';

import '../look/chalk.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import 'settings_view.dart';

/// What the app is made with, and under which licences: a paragraph each.
List<String> madeWith() => <String>[
  'Free to use, change and share, under the MIT License or the Apache '
      'License 2.0, whichever you choose.',
  'The interface is set in Libertinus Serif and Mono, and pages in '
      'Libertinus Sans, © The Libertinus Project Authors; text may be set in '
      'IBM Plex, © IBM Corp. Both under the SIL Open Font License 1.1.',
  if (ThingIcons.brought)
    'The icons beside things in lists are from the Papirus icon theme, © its '
        'contributors, under the GNU General Public License 3.0. With them in '
        'it, this package as a whole is passed on under that license; the '
        "app's own code is not."
  else
    "The icons beside things in lists are the system's, from its Papirus "
        'icon theme if it has it.',
];

/// The about page of the settings.
class AboutSettings extends StatelessWidget {
  const AboutSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final note = TextStyle(
      fontSize: Lettering.small,
      height: 1.45,
      color: context.tones.muted,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SettingsSection(
          title: 'aantekening',
          children: <Widget>[
            Text(
              'Notes by hand and by keyboard, kept in a folder of your '
              'choosing.',
              style: note,
            ),
            for (final paragraph in madeWith()) ...<Widget>[
              const SizedBox(height: 8),
              Text(paragraph, style: note),
            ],
          ],
        ),
      ],
    );
  }
}
