/// The words of a text box, or of a page of a PDF, to pick from and copy on
/// a phone (ADR 65): plain, at a size a finger can pick them at.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/motion.dart';
import '../look/panel.dart';
import '../look/tones.dart';

/// Shows [words] over the page.
Future<void> showWords(BuildContext context, String words) =>
    showAppDialog<void>(
      context: context,
      builder: (context) => PanelDialog.bare(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: SelectableText(
                  words,
                  style: TextStyle(
                    fontSize: Lettering.body,
                    height: Lettering.bodyHeight,
                    color: context.tones.text,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: <Widget>[
                  PillButton(
                    'Copy it all',
                    lit: true,
                    onPressed: () {
                      unawaited(Clipboard.setData(ClipboardData(text: words)));
                      Navigator.of(context).pop();
                    },
                  ),
                  PillButton(
                    'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
