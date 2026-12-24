/// Material's own roles in the colours, type and sizes of grondwet (ADR 66),
/// so that nothing falls back to Material's: one palette, each colour with
/// one job, Libertinus Serif, square, flat and still.
library;

import 'package:flutter/material.dart';

import 'chalk.dart';
import 'motion.dart';
import 'tones.dart';

/// The one theme of the app.
///
/// The frame is the board ([Chalk.board]) and its text bright; what is
/// picked or under the pointer lies on a raised band, its text as it was.
/// Corners are square; what floats is a solid panel in a frame of dim,
/// casting no shadow. Pressing something shows at once, and nothing moves.
abstract final class AppTheme {
  /// The theme for a pointer and a keyboard, and the one for a finger, in
  /// which nothing to touch is smaller than [Sizes.touch].
  static ThemeData chalk() => build();
  static ThemeData phone() => build(touched: true);

  /// What is pressed or typed in: square.
  static const OutlinedBorder square = RoundedRectangleBorder();

  static ThemeData build({bool touched = false}) {
    final rowSize = Size(0, touched ? Sizes.touch : Sizes.panelRow);
    final tones = Tones(touched: touched);
    final scheme = _scheme(tones);
    final text = _textTheme(tones);
    final floating = RoundedRectangleBorder(
      side: BorderSide(color: tones.frame),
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
    final button = _button(tones, text);
    final plain = _plainButton(button, tones);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      extensions: <ThemeExtension<Object?>>[tones],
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
      iconTheme: IconThemeData(color: tones.text, size: 18),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tones.emphasis,
        // Text selected would be reversed, board on bright; Flutter draws
        // the ground of a selection only, and leaves its words as they were.
        selectionColor: tones.line,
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
      inputDecorationTheme: _fields(tones),
      textButtonTheme: TextButtonThemeData(style: plain),
      outlinedButtonTheme: OutlinedButtonThemeData(style: plain),
      filledButtonTheme: _mainButton(button, tones),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          animationDuration: Duration.zero,
          shape: const WidgetStatePropertyAll<OutlinedBorder>(square),
          padding: const WidgetStatePropertyAll<EdgeInsets>(EdgeInsets.zero),
          minimumSize: WidgetStatePropertyAll<Size>(
            Size.square(touched ? Sizes.touch : Sizes.click),
          ),
          foregroundColor: _enabled(tones.text, tones.faint),
          overlayColor: overlay(),
          iconSize: const WidgetStatePropertyAll<double>(18),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: Radius.zero,
        thickness: const WidgetStatePropertyAll<double>(6),
        thumbColor: WidgetStatePropertyAll<Color>(tones.strongLine),
        crossAxisMargin: 0,
        mainAxisMargin: 0,
      ),
      progressIndicatorTheme: _progress(tones),
      tooltipTheme: _labels(tones),
      popupMenuTheme: _popups(tones, text, floating),
      menuTheme: MenuThemeData(style: _menuStyle(tones, floating)),
      menuBarTheme: MenuBarThemeData(style: _menuStyle(tones, floating)),
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(
          animationDuration: Duration.zero,
          shape: const WidgetStatePropertyAll<OutlinedBorder>(square),
          minimumSize: WidgetStatePropertyAll<Size>(rowSize),
          padding: const WidgetStatePropertyAll<EdgeInsets>(
            EdgeInsets.symmetric(horizontal: Sizes.panelPadding),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(text.bodyMedium),
          foregroundColor: _enabled(tones.text, tones.faint),
          iconColor: _enabled(tones.muted, tones.faint),
          iconSize: const WidgetStatePropertyAll<double>(18),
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
        titleTextStyle: Lettering.heading,
        contentTextStyle: text.bodyMedium,
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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

  /// What every kind of button with words in it shares.
  static ButtonStyle _button(Tones tones, TextTheme text) => ButtonStyle(
    animationDuration: Duration.zero,
    shape: const WidgetStatePropertyAll<OutlinedBorder>(square),
    padding: const WidgetStatePropertyAll<EdgeInsets>(
      EdgeInsets.symmetric(horizontal: 14),
    ),
    minimumSize: WidgetStatePropertyAll<Size>(
      Size(0, tones.touched ? Sizes.touch : Sizes.button),
    ),
    textStyle: WidgetStatePropertyAll<TextStyle?>(text.labelLarge),
    elevation: const WidgetStatePropertyAll<double>(0),
    overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
  );

  static bool _held(Set<WidgetState> states) =>
      states.contains(WidgetState.pressed);

  /// An ordinary button: raised, a border of dim under the pointer or with
  /// the keyboard on it, reversed while it is held down.
  static ButtonStyle _plainButton(ButtonStyle button, Tones tones) =>
      button.copyWith(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => _held(states) ? tones.emphasis : tones.lift,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => _held(states)
              ? tones.onEmphasis
              : states.contains(WidgetState.disabled)
              ? tones.faint
              : tones.text,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color:
                states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused)
                ? tones.strongLine
                : tones.lift,
          ),
        ),
      );

  /// What is typed into: raised, its border dim with the keyboard in it.
  static InputDecorationThemeData _fields(Tones tones) =>
      InputDecorationThemeData(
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
        filled: true,
        fillColor: tones.lift,
        hoverColor: Colors.transparent,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 10,
          vertical: tones.touched ? 10.5 : 2,
        ),
        // A field is raised, its border turning dim with the keyboard in it.
        // Only one border, by its state, so that a field asking for none
        // has none.
        border: WidgetStateInputBorder.resolveWith(
          (states) => OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: states.contains(WidgetState.error)
                  ? Chalk.red
                  : states.contains(WidgetState.focused)
                  ? tones.strongLine
                  : tones.lift,
            ),
          ),
        ),
      );

  /// The main button of a view, of which there is one at most: reversed.
  static FilledButtonThemeData _mainButton(ButtonStyle button, Tones tones) =>
      FilledButtonThemeData(
        style: button.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => _held(states) || states.contains(WidgetState.disabled)
                ? tones.lift
                : tones.emphasis,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? tones.faint
                : _held(states)
                ? tones.text
                : tones.onEmphasis,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused)
                ? BorderSide(color: tones.strongLine)
                : BorderSide.none,
          ),
        ),
      );

  /// What says what something is, once the pointer has rested on it.
  static TooltipThemeData _labels(Tones tones) => TooltipThemeData(
    waitDuration: const Duration(milliseconds: 350),
    // A finger has no pointer to rest on a thing: what a label would say
    // is in the row, or behind a long press (grondwet A4).
    triggerMode: tones.touched ? TooltipTriggerMode.manual : null,
    exitDuration: Duration.zero,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    constraints: const BoxConstraints(maxWidth: 460),
    // A little panel of its own, as the menus and dialogs are.
    decoration: BoxDecoration(
      color: tones.raised,
      border: Border.all(color: tones.frame),
    ),
    textStyle: TextStyle(
      fontFamily: Lettering.serif,
      fontSize: Lettering.small,
      height: Lettering.smallHeight,
      fontFeatures: Lettering.oldStyle,
      color: tones.text,
    ),
  );

  /// A menu that comes up at a button.
  static PopupMenuThemeData _popups(
    Tones tones,
    TextTheme text,
    OutlinedBorder floating,
  ) => PopupMenuThemeData(
    color: tones.raised,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    shadowColor: Colors.transparent,
    shape: floating,
    menuPadding: const EdgeInsets.all(4),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (states) => text.bodyMedium?.copyWith(
        color: states.contains(WidgetState.disabled) ? tones.faint : tones.text,
      ),
    ),
  );

  /// How far along something is: a line, as thin as the line of a tab.
  static ProgressIndicatorThemeData _progress(Tones tones) =>
      ProgressIndicatorThemeData(
        color: tones.emphasis,
        linearTrackColor: tones.line,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 2,
        // ignore: deprecated_member_use
        year2023: true,
        borderRadius: BorderRadius.zero,
      );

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

  /// The six sizes there are (grondwet 3.2): running text 18 on a row of 27,
  /// what is said about it 15 on a row of 21, and for the little that is
  /// larger 24, 30 and 34, all in the regular weight, old-style figures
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
      displayLarge: style(Lettering.day, height: 46 / Lettering.day),
      displayMedium: style(Lettering.day, height: 46 / Lettering.day),
      displaySmall: style(Lettering.result, height: 48 / Lettering.result),
      headlineLarge: style(Lettering.result, height: 48 / Lettering.result),
      headlineMedium: style(Lettering.line, height: Lettering.lineHeight),
      headlineSmall: style(Lettering.line, height: Lettering.lineHeight),
      titleLarge: style(Lettering.line, height: Lettering.lineHeight),
      titleMedium: style(Lettering.body),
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
