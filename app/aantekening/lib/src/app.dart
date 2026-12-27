/// The application root.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'commands/typing_keys.dart';
import 'editor/text/formula_preamble.dart';
import 'editor/text/text_styles.dart';
import 'look/appearance.dart';
import 'look/palette.dart';
import 'look/theme.dart';
import 'look/tones.dart';
import 'preferences.dart';
import 'reading/reading.dart';
import 'reading/reading_shell.dart';
import 'shell/here_colour.dart';
import 'shell/home_shell.dart';

/// The root widget.
class AantekeningApp extends ConsumerWidget {
  const AantekeningApp({super.key});

  /// The one look, for a mouse and for fingers, once for each colour where one
  /// is has, one for each notebook.
  static final Map<Color, ThemeData> _desk = <Color, ThemeData>{};
  static final Map<Color, ThemeData> _phone = <Color, ThemeData>{};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Nothing is drawn until the appearance chosen is known, so the window
    // does not open in one and change to another.
    if (ref.watch(preferencesProvider).isLoading) return const SizedBox();
    final appearance = ref.watch(appearanceProvider);
    // On a phone the notes are only read (ADR 65).
    final reading = ref.watch(readingProvider);
    final here = ref.watch(hereColourProvider);
    final theme = reading
        ? _phone.putIfAbsent(here, () => AppTheme.phone(here: here))
        : _desk.putIfAbsent(here, () => AppTheme.desk(here: here));
    return MaterialApp(
      title: 'aantekening',
      debugShowCheckedModeBanner: false,
      // One look (ADR 68): dark, whatever the system asks.
      themeMode: ThemeMode.dark,
      theme: theme,
      darkTheme: theme,
      themeAnimationStyle: AnimationStyle.noAnimation,
      // Scroll behaviour is widened so that the canvas and the navigation panes
      // respond to a trackpad and a stylus, not only to a mouse wheel.
      scrollBehavior: const _AppScrollBehavior(),
      builder: (context, child) => InterfaceScale(
        scale: appearance.scale,
        child: TypingKeys(child: FormulaPreambleScope(child: child!)),
      ),
      home: reading ? const ReadingShell() : const HomeShell(),
    );
  }
}

/// Draws [child] [scale] times the size it is laid out at, all of it —
/// menus, dialogs and the page among it — as a browser zooms a page.
class InterfaceScale extends StatelessWidget {
  const InterfaceScale({required this.scale, required this.child, super.key});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (scale == 1) return child;
    final media = MediaQuery.of(context);
    final size = media.size / scale;
    return MediaQuery(
      data: media.copyWith(
        size: size,
        devicePixelRatio: media.devicePixelRatio * scale,
        padding: media.padding / scale,
        viewPadding: media.viewPadding / scale,
        viewInsets: media.viewInsets / scale,
      ),
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: size, child: child),
      ),
    );
  }
}

/// Registers the licences of the typefaces the app carries: Source Sans and
/// Source Code, which the interface and new pages are set in, Libertinus,
/// which older pages are, IBM Plex, for text set in it, Carlito, which text
/// set in Calibri is drawn in, and Inconsolata, which text set in Consolas
/// is.
void registerFontLicence() => LicenseRegistry.addLicense(() async* {
  yield LicenseEntryWithLineBreaks(<String>[
    Lettering.sans,
    Lettering.mono,
  ], await rootBundle.loadString('fonts/Source-OFL.txt'));
  yield LicenseEntryWithLineBreaks(<String>[
    'Libertinus Sans',
    'Libertinus Serif',
  ], await rootBundle.loadString('fonts/Libertinus-OFL.txt'));
  yield LicenseEntryWithLineBreaks(<String>[
    'IBM Plex Sans',
    'IBM Plex Mono',
  ], await rootBundle.loadString('fonts/OFL.txt'));
  yield LicenseEntryWithLineBreaks(<String>[
    'Carlito',
  ], await rootBundle.loadString('fonts/Carlito-OFL.txt'));
  yield LicenseEntryWithLineBreaks(<String>[
    RichTextStyles.consolasMeasure,
  ], await rootBundle.loadString('fonts/Inconsolata-OFL.txt'));
});

class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };

  /// Under a finger a list stretches where it ends, so that one that has
  /// ended can be told from one that is stuck (grondwet A4); under a wheel it
  /// stops.
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => context.tones.touched
      ? StretchingOverscrollIndicator(
          axisDirection: details.direction,
          clipBehavior: details.decorationClipBehavior ?? Clip.hardEdge,
          child: child,
        )
      : child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}
