/// The words of a text box, or of a page of a PDF, to pick from and copy on
/// a phone (ADR 65): plain, at a size a finger can pick them at.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../look/controls.dart';
import '../look/palette.dart';
import '../look/tones.dart';
import 'foot_panel.dart';

/// Shows [words] over the page.
Future<void> showWords(BuildContext context, String words) =>
    showFootPanel<void>(
      context: context,
      title: 'Words to copy',
      builder: (context) => <Widget>[
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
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
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(
            child: PillButton(
              'Copy it all',
              lit: true,
              onPressed: () {
                unawaited(Clipboard.setData(ClipboardData(text: words)));
                Navigator.of(context).pop();
              },
            ),
          ),
        ),
      ],
    );
