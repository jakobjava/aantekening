/// What the app is, and whose work it is set in.
library;

import 'package:flutter/material.dart';

import '../look/palette.dart';
import 'settings_view.dart';

/// What the app is made with, and under which licences: a paragraph each.
List<String> madeWith() => <String>[
  'Free to use, change and share, under the MIT License or the Apache '
      'License 2.0, whichever you choose.',
  'The interface and the pages are set in Source Sans and Source Code, '
      '© Adobe; older pages in Libertinus, © The Libertinus Project '
      'Authors; text may be set in IBM Plex, © IBM Corp. All under the SIL '
      'Open Font License 1.1.',
];

/// The about page of the settings.
class AboutSettings extends StatelessWidget {
  const AboutSettings({super.key});

  @override
  Widget build(BuildContext context) => SettingsSection(
    title: 'aantekening',
    children: <Widget>[
      for (final paragraph in <String>[
        'Notes by hand and by keyboard, kept in a folder of your choosing.',
        ...madeWith(),
      ])
        SettingBlock(child: Text(paragraph, style: Lettering.aside)),
    ],
  );
}
