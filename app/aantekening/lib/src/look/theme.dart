/// Material's own roles in the colours, type, corners and movement of
/// grondwet (ADR 68), so that nothing falls back to Material's.
library;

import 'package:flutter/material.dart';

import 'page_slide.dart';
import 'palette.dart';
import 'tones.dart';

/// The one theme of the app.
///
/// Dark and quiet round the page ([Palette]); what is picked lies on a band,
/// its text as it was. Corners are soft ([Corners]), what floats casts a
/// shadow, and what moves does so as an answer ([Motion]).
abstract final class AppTheme {
  /// The theme for a pointer and a keyboard, and the one for a finger, in
  /// which nothing to touch is smaller than [Sizes.touch].
  /// For a window in which where one is has the colour [here].
  static ThemeData desk({Color here = Palette.blue}) => build(here: here);
  static ThemeData phone({Color here = Palette.blue}) =>
      build(touched: true, here: here);

  /// What is pressed or typed in, and what is small.
  static const OutlinedBorder soft = RoundedRectangleBorder(
    borderRadius: Corners.row,
  );
  static const OutlinedBorder small = RoundedRectangleBorder(
    borderRadius: Corners.tab,
  );

  static ThemeData build({bool touched = false, Color here = Palette.blue}) {
    final rowSize = Size(0, touched ? Sizes.touch : Sizes.panelRow);
    final tones = Tones(touched: touched, here: here);
    final scheme = _scheme(tones);
    final text = _textTheme(tones);
    final floating = RoundedRectangleBorder(
      borderRadius: Corners.float,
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
      fontFamily: Lettering.sans,
      textTheme: text,
      // As large as each says it is: a denser one takes 8 off every button
      // and field.
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      splashFactory: NoSplash.splashFactory,
      scaffoldBackgroundColor: tones.base,
      canvasColor: tones.base,
      cardColor: tones.base,
      dividerColor: tones.line,
      hoverColor: touched ? Colors.transparent : tones.veil,
      focusColor: tones.veil,
      highlightColor: tones.lift,
      splashColor: Colors.transparent,
      disabledColor: tones.faint,
      shadowColor: Colors.transparent,
      iconTheme: IconThemeData(color: tones.text, size: Sizes.icon),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tones.here,
        selectionColor: tones.here.withValues(alpha: 0.3),
        selectionHandleColor: tones.here,
      ),
      dividerTheme: DividerThemeData(space: 1, thickness: 1, color: tones.line),
      listTileTheme: ListTileThemeData(
        dense: true,
        shape: soft,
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
          shape: const WidgetStatePropertyAll<OutlinedBorder>(small),
          padding: const WidgetStatePropertyAll<EdgeInsets>(EdgeInsets.zero),
          minimumSize: WidgetStatePropertyAll<Size>(
            Size.square(touched ? Sizes.touch : Sizes.click),
          ),
          foregroundColor: _enabled(tones.text, tones.faint),
          overlayColor: overlay(),
          iconSize: const WidgetStatePropertyAll<double>(Sizes.icon),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(3),
        thickness: const WidgetStatePropertyAll<double>(6),
        thumbColor: WidgetStatePropertyAll<Color>(tones.frame),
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
          shape: const WidgetStatePropertyAll<OutlinedBorder>(soft),
          minimumSize: WidgetStatePropertyAll<Size>(rowSize),
          padding: const WidgetStatePropertyAll<EdgeInsets>(
            EdgeInsets.symmetric(horizontal: 10),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(text.bodyMedium),
          foregroundColor: _enabled(tones.text, tones.faint),
          iconColor: _enabled(tones.muted, tones.faint),
          iconSize: const WidgetStatePropertyAll<double>(Sizes.icon),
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
        shape: RoundedRectangleBorder(
          borderRadius: Corners.row,
          side: BorderSide(color: tones.line),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: Corners.row,
          side: BorderSide(color: tones.line),
        ),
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
        shape: const RoundedRectangleBorder(borderRadius: Corners.foot),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: tones.raised,
        elevation: 0,
        shadowColor: Colors.transparent,
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          for (final platform in TargetPlatform.values)
            platform: const PageSlide(),
        },
      ),
    );
  }

  /// What every kind of button with words in it shares.
  static ButtonStyle _button(Tones tones, TextTheme text) => ButtonStyle(
    animationDuration: Duration.zero,
    shape: const WidgetStatePropertyAll<OutlinedBorder>(soft),
    padding: const WidgetStatePropertyAll<EdgeInsets>(
      EdgeInsets.symmetric(horizontal: 12),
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

  /// An ordinary button: raised within a hairline, so that it is seen on a
  /// panel as on the base, picked under the pointer and while it is held
  /// down, its edge blue while the keyboard is on it.
  static ButtonStyle _plainButton(ButtonStyle button, Tones tones) =>
      button.copyWith(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => _held(states) || states.contains(WidgetState.hovered)
              ? tones.lift
              : tones.control,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? tones.faint : tones.text,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.focused)
                ? tones.strongLine
                : states.contains(WidgetState.disabled)
                ? tones.line
                : tones.frame,
          ),
        ),
      );

  /// What is typed into: raised within a hairline, which is blue with the
  /// keyboard in it.
  static InputDecorationThemeData _fields(Tones tones) =>
      InputDecorationThemeData(
        isDense: true,
        hintStyle: TextStyle(color: tones.faint),
        labelStyle: TextStyle(color: tones.muted),
        floatingLabelStyle: TextStyle(color: tones.muted),
        helperStyle: TextStyle(color: tones.muted, fontSize: Lettering.small),
        helperMaxLines: 3,
        errorStyle: const TextStyle(
          color: Palette.redWords,
          fontSize: Lettering.small,
        ),
        filled: true,
        fillColor: tones.control,
        hoverColor: Colors.transparent,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 10,
          vertical: tones.touched ? 13 : 4.5,
        ),
        // Only one border, by its state, so that a field asking for none
        // has none.
        border: WidgetStateInputBorder.resolveWith(
          (states) => OutlineInputBorder(
            borderRadius: Corners.row,
            borderSide: BorderSide(
              color: states.contains(WidgetState.error)
                  ? Palette.red
                  : states.contains(WidgetState.focused)
                  ? tones.strongLine
                  : tones.frame,
            ),
          ),
        ),
      );

  /// The main button of a view, of which there is one at most: dark on the
  /// colour of the text.
  static FilledButtonThemeData _mainButton(ButtonStyle button, Tones tones) =>
      FilledButtonThemeData(
        style: button.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? tones.control
                : _held(states) || states.contains(WidgetState.hovered)
                ? tones.muted
                : tones.emphasis,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? tones.faint
                : tones.onEmphasis,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? BorderSide(color: tones.strongLine, width: 2)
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
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    constraints: const BoxConstraints(maxWidth: 460),
    // A little panel of its own, as the menus and dialogs are.
    decoration: BoxDecoration(
      color: tones.raised,
      borderRadius: Corners.row,
      border: Border.all(color: tones.frame),
      boxShadow: Shadows.float,
    ),
    textStyle: TextStyle(
      fontFamily: Lettering.sans,
      fontSize: Lettering.small,
      height: Lettering.smallHeight,
      leadingDistribution: Lettering.even,
      fontFeatures: Lettering.lining,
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
    menuPadding: const EdgeInsets.all(Sizes.panelRows),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (states) => text.bodyMedium?.copyWith(
        color: states.contains(WidgetState.disabled) ? tones.faint : tones.text,
      ),
    ),
  );

  /// How far along something is: a line of 3.
  static ProgressIndicatorThemeData _progress(Tones tones) =>
      ProgressIndicatorThemeData(
        color: tones.here,
        linearTrackColor: tones.line,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 3,
        // ignore: deprecated_member_use
        year2023: true,
        borderRadius: Corners.mark,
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
        padding: const WidgetStatePropertyAll<EdgeInsets>(
          EdgeInsets.all(Sizes.panelRows),
        ),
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
    primary: tones.here,
    onPrimary: Palette.base,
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
    error: Palette.red,
    onError: tones.base,
    errorContainer: tones.hover,
    onErrorContainer: Palette.red,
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

  /// The sizes there are (grondwet 3.2, A3): 15 and 13, a little larger for a
  /// finger, and 27 in the Serif for the name of what is open.
  static TextTheme _textTheme(Tones tones) {
    TextStyle style(double size, {FontWeight? weight, double? height}) =>
        TextStyle(
          fontFamily: Lettering.sans,
          fontSize: size,
          fontWeight: weight ?? FontWeight.w400,
          height: height ?? Lettering.bodyHeight,
          leadingDistribution: Lettering.even,
          letterSpacing: 0,
          fontFeatures: Lettering.lining,
          color: tones.text,
        );
    final body = style(tones.body);
    final small = style(tones.small, height: Lettering.smallHeight);
    final heading = style(tones.body, weight: FontWeight.w700);
    const line = Lettering.line;
    return TextTheme(
      displayLarge: Lettering.title,
      displayMedium: Lettering.title,
      displaySmall: Lettering.title,
      headlineLarge: Lettering.title,
      headlineMedium: Lettering.title,
      headlineSmall: Lettering.title,
      titleLarge: style(line, height: Lettering.lineHeight),
      titleMedium: body,
      titleSmall: heading,
      bodyLarge: body,
      bodyMedium: body,
      bodySmall: small,
      labelLarge: body,
      labelMedium: small,
      labelSmall: small,
    );
  }
}
