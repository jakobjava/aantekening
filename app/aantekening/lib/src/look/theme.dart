/// The application's visual language: the chalk look (ADR 61) — the sway
/// config's palette, each colour with one job, Libertinus Serif set as
/// basis sets it, square, flat and still.
library;

import 'package:flutter/material.dart';

import 'chalk.dart';
import 'motion.dart';
import 'tones.dart';

/// The one theme of the app.
///
/// The frame is the board ([Chalk.board]) and its text the chalk; what has
/// the focus or is picked is bright, and the few colours there are each
/// keep to their job. Corners are square; what floats is a solid panel
/// within a hairline rule, casting no shadow. Pressing something shows at
/// once, and nothing moves.
abstract final class AppTheme {
  /// The theme.
  static ThemeData chalk() => build();

  /// What is pressed or typed in: square.
  static const OutlinedBorder square = RoundedRectangleBorder();

  static ThemeData build() {
    const tones = Tones();
    final scheme = _scheme(tones);
    final text = _textTheme(tones);
    final edge = BorderSide(color: tones.strongLine);
    final floating = RoundedRectangleBorder(
      side: BorderSide(color: tones.glassRim),
    );
    WidgetStateProperty<Color?> overlay({Color? pressed}) =>
        WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return pressed ?? tones.lift;
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused)) {
            return tones.veil;
          }
          return null;
        });
    final buttonText = text.labelLarge;
    const buttonPadding = EdgeInsets.symmetric(horizontal: 14);
    const buttonSize = Size(0, 34);
    // What every kind of button with words in it shares.
    final button = ButtonStyle(
      animationDuration: Duration.zero,
      shape: const WidgetStatePropertyAll<OutlinedBorder>(square),
      padding: const WidgetStatePropertyAll<EdgeInsets>(buttonPadding),
      minimumSize: const WidgetStatePropertyAll<Size>(buttonSize),
      textStyle: WidgetStatePropertyAll<TextStyle?>(buttonText),
      elevation: const WidgetStatePropertyAll<double>(0),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      extensions: const <ThemeExtension<Object?>>[tones],
      fontFamily: Lettering.serif,
      textTheme: text,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      splashFactory: NoSplash.splashFactory,
      scaffoldBackgroundColor: tones.base,
      canvasColor: tones.base,
      cardColor: tones.base,
      dividerColor: tones.line,
      hoverColor: tones.veil,
      focusColor: tones.veil,
      highlightColor: tones.lift,
      splashColor: Colors.transparent,
      disabledColor: tones.faint,
      shadowColor: Colors.transparent,
      iconTheme: IconThemeData(color: tones.text, size: 16),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tones.emphasis,
        selectionColor: Chalk.blue.withValues(alpha: 0.35),
        selectionHandleColor: tones.emphasis,
      ),
      dividerTheme: DividerThemeData(space: 1, thickness: 1, color: tones.line),
      listTileTheme: ListTileThemeData(
        dense: true,
        shape: square,
        horizontalTitleGap: 8,
        minLeadingWidth: 0,
        selectedColor: tones.emphasis,
        selectedTileColor: tones.selection,
        textColor: tones.text,
        iconColor: tones.muted,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        isDense: true,
        hintStyle: TextStyle(color: tones.faint),
        labelStyle: TextStyle(color: tones.muted),
        floatingLabelStyle: TextStyle(color: tones.muted),
        helperStyle: TextStyle(color: tones.muted, fontSize: Lettering.small),
        helperMaxLines: 3,
        errorStyle: const TextStyle(
          color: Chalk.red,
          fontSize: Lettering.small,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        // Only the shape: the edge takes its colour from the field's state —
        // strong at rest, bright with the keyboard in it — and a field that
        // asks for no edge has none.
        border: const OutlineInputBorder(borderRadius: BorderRadius.zero),
      ),
      textButtonTheme: TextButtonThemeData(
        style: button.copyWith(
          foregroundColor: _enabled(tones.text, tones.faint),
          overlayColor: overlay(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: button.copyWith(
          foregroundColor: _enabled(tones.text, tones.faint),
          overlayColor: overlay(),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? tones.line
                  : tones.strongLine,
            ),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: button.copyWith(
          backgroundColor: _enabled(tones.emphasis, tones.line),
          foregroundColor: _enabled(tones.onEmphasis, tones.faint),
          overlayColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.pressed) ||
                    states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused)
                ? tones.onEmphasis.withValues(alpha: 0.14)
                : null,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          animationDuration: Duration.zero,
          shape: const WidgetStatePropertyAll<OutlinedBorder>(square),
          padding: const WidgetStatePropertyAll<EdgeInsets>(EdgeInsets.zero),
          minimumSize: const WidgetStatePropertyAll<Size>(Size.square(28)),
          foregroundColor: _enabled(tones.text, tones.faint),
          overlayColor: overlay(),
          iconSize: const WidgetStatePropertyAll<double>(16),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          animationDuration: Duration.zero,
          shape: const WidgetStatePropertyAll<OutlinedBorder>(square),
          side: WidgetStatePropertyAll<BorderSide>(edge),
          textStyle: WidgetStatePropertyAll<TextStyle?>(buttonText),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? tones.selection : null,
          ),
          foregroundColor: _enabled(tones.text, tones.faint),
          overlayColor: overlay(),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(),
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.disabled)
                ? tones.line
                : states.contains(WidgetState.selected)
                ? tones.emphasis
                : tones.strongLine,
          ),
        ),
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? tones.emphasis : null,
        ),
        checkColor: WidgetStatePropertyAll<Color>(tones.onEmphasis),
        overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        splashRadius: 0,
        visualDensity: VisualDensity.compact,
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: Radius.zero,
        thickness: const WidgetStatePropertyAll<double>(4),
        thumbColor: WidgetStatePropertyAll<Color>(tones.muted),
        crossAxisMargin: 0,
        mainAxisMargin: 0,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: tones.emphasis,
        linearTrackColor: tones.line,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 2,
        // ignore: deprecated_member_use
        year2023: true,
        borderRadius: BorderRadius.zero,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        exitDuration: Duration.zero,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        // A little panel of its own, as the menus and dialogs are.
        decoration: BoxDecoration(
          color: tones.raised,
          border: Border.all(color: tones.glassRim),
        ),
        textStyle: TextStyle(
          fontFamily: Lettering.serif,
          fontSize: Lettering.small,
          height: Lettering.smallHeight,
          fontFeatures: Lettering.oldStyle,
          color: tones.text,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: tones.raised,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: floating,
        menuPadding: const EdgeInsets.all(4),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.bodyMedium?.copyWith(
            color: states.contains(WidgetState.disabled)
                ? tones.faint
                : tones.text,
          ),
        ),
      ),
      menuTheme: MenuThemeData(style: _menuStyle(tones, floating)),
      menuBarTheme: MenuBarThemeData(style: _menuStyle(tones, floating)),
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(
          animationDuration: Duration.zero,
          shape: const WidgetStatePropertyAll<OutlinedBorder>(square),
          minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 32)),
          padding: const WidgetStatePropertyAll<EdgeInsets>(
            EdgeInsets.symmetric(horizontal: 12),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(text.bodyMedium),
          foregroundColor: _enabled(tones.text, tones.faint),
          iconColor: _enabled(tones.muted, tones.faint),
          iconSize: const WidgetStatePropertyAll<double>(14),
          overlayColor: overlay(),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: _menuStyle(tones, floating),
        textStyle: text.bodyMedium,
      ),
      // How a dialog is laid out; it is on a panel ([PanelDialog]).
      dialogTheme: DialogThemeData(
        insetPadding: const EdgeInsets.all(24),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      ),
      // Where a message is; it is on a panel ([AppMessages]).
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        width: 560,
      ),
      cardTheme: CardThemeData(
        color: tones.base,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(side: BorderSide(color: tones.line)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(side: BorderSide(color: tones.line)),
        backgroundColor: tones.base,
        selectedColor: tones.selection,
        labelStyle: text.labelMedium,
        side: BorderSide(color: tones.line),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tones.raised,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: floating,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: tones.raised,
        elevation: 0,
        shadowColor: Colors.transparent,
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          for (final platform in TargetPlatform.values)
            platform: const SuddenPageTransitions(),
        },
      ),
    );
  }

  static MenuStyle _menuStyle(Tones tones, OutlinedBorder floating) =>
      MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(tones.raised),
        surfaceTintColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
        elevation: const WidgetStatePropertyAll<double>(0),
        shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        shape: WidgetStatePropertyAll<OutlinedBorder>(floating),
        padding: const WidgetStatePropertyAll<EdgeInsets>(EdgeInsets.all(4)),
      );

  /// [enabled], or [disabled] while the control cannot be used.
  static WidgetStateProperty<Color> _enabled(Color enabled, Color disabled) =>
      WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? disabled : enabled,
      );

  /// Material's colour roles, each given a colour of the palette, so any
  /// widget left to the theme's colours is drawn in them too.
  static ColorScheme _scheme(Tones tones) => ColorScheme(
    brightness: Brightness.dark,
    primary: tones.emphasis,
    onPrimary: tones.onEmphasis,
    primaryContainer: tones.selection,
    onPrimaryContainer: tones.emphasis,
    secondary: tones.emphasis,
    onSecondary: tones.onEmphasis,
    secondaryContainer: tones.selection,
    onSecondaryContainer: tones.emphasis,
    tertiary: tones.emphasis,
    onTertiary: tones.onEmphasis,
    tertiaryContainer: tones.selection,
    onTertiaryContainer: tones.emphasis,
    error: Chalk.red,
    onError: tones.base,
    errorContainer: tones.hover,
    onErrorContainer: Chalk.red,
    surface: tones.base,
    onSurface: tones.text,
    onSurfaceVariant: tones.muted,
    surfaceDim: tones.base,
    surfaceBright: tones.base,
    surfaceContainerLowest: tones.base,
    surfaceContainerLow: tones.base,
    surfaceContainer: tones.base,
    surfaceContainerHigh: tones.hover,
    surfaceContainerHighest: tones.pressed,
    surfaceTint: Colors.transparent,
    outline: tones.strongLine,
    outlineVariant: tones.line,
    shadow: Colors.transparent,
    scrim: Colors.transparent,
    inverseSurface: tones.text,
    onInverseSurface: tones.base,
    inversePrimary: tones.base,
  );

  /// basis's sizes: running text 18 on a row of 27, what is secondary 15 on
  /// a row of 21, titles larger in the regular weight, old-style figures
  /// throughout.
  static TextTheme _textTheme(Tones tones) {
    TextStyle style(
      double size, {
      FontWeight weight = FontWeight.w400,
      double? height,
    }) => TextStyle(
      fontFamily: Lettering.serif,
      fontSize: size,
      fontWeight: weight,
      height:
          height ??
          (size <= Lettering.small
              ? Lettering.smallHeight
              : Lettering.bodyHeight),
      letterSpacing: 0,
      fontFeatures: Lettering.oldStyle,
      color: tones.text,
    );
    return TextTheme(
      displayLarge: style(40, height: 1.15),
      displayMedium: style(34, height: 1.15),
      displaySmall: style(30, height: 1.2),
      headlineLarge: style(28, height: 1.2),
      headlineMedium: style(26, height: 1.25),
      headlineSmall: style(24, height: 1.25),
      titleLarge: style(Lettering.title, height: 1.3),
      titleMedium: style(20, height: 1.35),
      titleSmall: style(Lettering.body, weight: FontWeight.w600),
      bodyLarge: style(Lettering.body),
      bodyMedium: style(Lettering.body),
      bodySmall: style(Lettering.small),
      labelLarge: style(Lettering.body),
      labelMedium: style(Lettering.small),
      labelSmall: style(Lettering.small),
    );
  }
}
