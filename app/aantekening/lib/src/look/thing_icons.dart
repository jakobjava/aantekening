/// The icons of Papirus beside things in lists (ADR 67): a notebook, a
/// section, a page, a chat, and a file by its kind, to find them by.
///
/// On Linux they are the system's, taken from its Papirus-Dark theme by
/// name; elsewhere the app brings them (`assets/papirus`). A Linux without
/// the theme has none, and its lists then have no column for them.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;

import 'chalk.dart';
import 'thing.dart';
import 'tones.dart';

export 'thing.dart';

/// The icons, read once as the app starts.
abstract final class ThingIcons {
  static final ValueNotifier<Map<Thing, ui.Picture>> _drawn =
      ValueNotifier<Map<Thing, ui.Picture>>(const <Thing, ui.Picture>{});

  /// Whether the app brings them itself, rather than taking the system's.
  static bool get brought => !Platform.isLinux;

  /// How large each is drawn in the theme.
  static const double _side = 22;

  /// Reads them: from the system's theme on Linux, from the app elsewhere —
  /// or with [read], which gives the drawing of a thing, or null for none.
  static Future<void> load({
    Future<String?> Function(Thing thing)? read,
  }) async {
    final source = read ?? (brought ? _fromApp : _fromTheme(themeFolder()));
    final drawn = <Thing, ui.Picture>{};
    for (final thing in Thing.values) {
      try {
        final drawing = await source(thing);
        if (drawing == null) continue;
        final read = await vg.loadPicture(SvgStringLoader(drawing), null);
        drawn[thing] = read.picture;
      } on Object {
        // Without its icon it has its name still.
        continue;
      }
    }
    _drawn.value = drawn;
  }

  /// As if none had been read, for a test to leave none to the next.
  @visibleForTesting
  static void forget() => _drawn.value = const <Thing, ui.Picture>{};

  static Future<String?> _fromApp(Thing thing) =>
      rootBundle.loadString('assets/papirus/${thing.icon}.svg');

  static Future<String?> Function(Thing) _fromTheme(Directory? theme) =>
      (thing) async {
        if (theme == null) return null;
        final file = File(
          p.join(theme.path, '22x22', thing.folder, '${thing.icon}.svg'),
        );
        return file.existsSync() ? file.readAsString() : null;
      };

  /// The folder of Papirus-Dark on this computer, where the desktop's
  /// standard says themes are looked for, the person's own first; null if it
  /// is not installed.
  static Directory? themeFolder({Map<String, String>? environment}) {
    final env = environment ?? Platform.environment;
    String or(String name, String otherwise) {
      final value = env[name] ?? '';
      return value.isEmpty ? otherwise : value;
    }

    final home = env['HOME'] ?? '';
    final places = <String>[
      if (home.isNotEmpty) ...<String>[
        p.join(home, '.icons'),
        p.join(or('XDG_DATA_HOME', p.join(home, '.local', 'share')), 'icons'),
      ],
      for (final folder in or(
        'XDG_DATA_DIRS',
        '/usr/local/share:/usr/share',
      ).split(':'))
        p.join(folder, 'icons'),
    ];
    for (final place in places) {
      final theme = Directory(p.join(place, 'Papirus-Dark'));
      if (theme.existsSync()) return theme;
    }
    return null;
  }
}

/// The icon of [thing] in a column of its own, before its name in a list:
/// the name begins at the same place in every row. Nothing at all where
/// there are no icons.
class ThingIcon extends StatelessWidget {
  const ThingIcon(this.thing, {this.beside = false, super.key})
    : _empty = false;

  /// The column without an icon, for a row of something that has none among
  /// rows that have.
  const ThingIcon.none({this.beside = false, super.key})
    : thing = Thing.page,
      _empty = true;

  final Thing thing;

  /// Whether it stands beside two lines of text rather than one, and so is
  /// larger.
  final bool beside;
  final bool _empty;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<Map<Thing, ui.Picture>>(
        valueListenable: ThingIcons._drawn,
        builder: (context, drawn, _) {
          if (drawn.isEmpty) return const SizedBox.shrink();
          final touched = context.tones.touched;
          final side = beside && !touched
              ? Sizes.iconBeside
              : touched
              ? Sizes.touchIcon
              : Sizes.icon;
          final room = touched
              ? Sizes.touchIconRoom
              : side + Sizes.iconRoom - Sizes.icon;
          return SizedBox(
            width: room,
            height: side,
            child: _empty
                ? null
                : Align(
                    alignment: Alignment.centerLeft,
                    child: CustomPaint(
                      size: Size.square(side),
                      painter: _Drawn(drawn[thing]),
                    ),
                  ),
          );
        },
      );
}

class _Drawn extends CustomPainter {
  const _Drawn(this.picture);

  final ui.Picture? picture;

  @override
  void paint(Canvas canvas, Size size) {
    final picture = this.picture;
    if (picture == null) return;
    canvas
      ..save()
      ..scale(size.width / ThingIcons._side)
      ..drawPicture(picture)
      ..restore();
  }

  @override
  bool shouldRepaint(_Drawn old) => !identical(old.picture, picture);
}
