import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'triply_tokens.dart';

/// Status-bar / navigation-bar styling for Triply's light canvas.
const SystemUiOverlayStyle kTriplySystemUiStyle = SystemUiOverlayStyle(
  statusBarColor: Color(0x00000000),
  statusBarIconBrightness: Brightness.dark, // Android
  statusBarBrightness: Brightness.light, // iOS
  systemNavigationBarColor: TriplyColors.canvas,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// Applies [kTriplySystemUiStyle] to everything below it.
class TriplySystemUi extends StatelessWidget {
  const TriplySystemUi({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kTriplySystemUiStyle,
      child: child,
    );
  }
}

/// The one and only Triply theme. Build it once in `MaterialApp`.
ThemeData buildTriplyTheme() {
  const scheme = ColorScheme.light(
    primary: TriplyColors.skyDeep,
    onPrimary: Colors.white,
    primaryContainer: TriplyColors.sky,
    onPrimaryContainer: TriplyColors.ink,
    secondary: TriplyColors.skyDeep,
    onSecondary: Colors.white,
    error: TriplyColors.fieldError,
    onError: Colors.white,
    surface: TriplyColors.surface,
    onSurface: TriplyColors.ink,
    onSurfaceVariant: TriplyColors.inkMuted,
    outline: TriplyColors.outline,
    outlineVariant: TriplyColors.divider,
  );

  const textTheme = TextTheme(
    displaySmall: TriplyType.display,
    headlineMedium: TriplyType.headline,
    headlineSmall: TriplyType.headline,
    titleLarge: TriplyType.title,
    titleMedium: TriplyType.title,
    titleSmall: TriplyType.label,
    bodyLarge: TriplyType.body,
    bodyMedium: TriplyType.bodySm,
    bodySmall: TriplyType.caption,
    labelLarge: TriplyType.label,
    labelMedium: TriplyType.caption,
    labelSmall: TriplyType.caption,
  );

  final controlShape = RoundedRectangleBorder(
    borderRadius: TriplyRadii.controlRadius,
  );

  OutlineInputBorder fieldBorder(Color color, [double width = 1.5]) {
    return OutlineInputBorder(
      borderRadius: TriplyRadii.controlRadius,
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return ThemeData(
    useMaterial3: true,
    fontFamily: kTriplyFontFamily,
    colorScheme: scheme,
    scaffoldBackgroundColor: TriplyColors.canvas,
    textTheme: textTheme,
    iconTheme: const IconThemeData(
      color: TriplyColors.inkMuted,
      size: TriplyIconSize.md,
    ),
    dividerTheme: const DividerThemeData(
      color: TriplyColors.divider,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: TriplyColors.skyDeep,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: TriplyColors.skyDeep,
      selectionColor: Color(0x55A9D1EF),
      selectionHandleColor: TriplyColors.skyDeep,
    ),

    // ---- App bar -------------------------------------------------------
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: TriplyColors.ink,
      titleTextStyle: TriplyType.title,
      iconTheme: const IconThemeData(
        color: TriplyColors.ink,
        size: TriplyIconSize.md,
      ),
      systemOverlayStyle: kTriplySystemUiStyle,
    ),

    // ---- Text fields ---------------------------------------------------
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: TriplyColors.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: TriplySpacing.md,
        vertical: 17,
      ),
      labelStyle: TriplyType.body.copyWith(color: TriplyColors.inkMuted),
      floatingLabelStyle: TriplyType.caption.copyWith(
        color: TriplyColors.skyDeep,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: TriplyType.body.copyWith(color: TriplyColors.inkFaint),
      helperStyle: TriplyType.caption,
      errorStyle: TriplyType.caption.copyWith(color: TriplyColors.fieldError),
      errorMaxLines: 3,
      prefixIconColor: TriplyColors.inkMuted,
      suffixIconColor: TriplyColors.inkMuted,
      border: fieldBorder(TriplyColors.outline),
      enabledBorder: fieldBorder(TriplyColors.outline),
      focusedBorder: fieldBorder(TriplyColors.skyDeep, 2),
      errorBorder: fieldBorder(TriplyColors.fieldError),
      focusedErrorBorder: fieldBorder(TriplyColors.fieldError, 2),
      disabledBorder: fieldBorder(TriplyColors.divider),
    ),

    // ---- Buttons -------------------------------------------------------
    // Primary: pastel sky fill, ink label.
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return TriplyColors.skyDisabled;
          }
          if (states.contains(WidgetState.pressed)) {
            return TriplyColors.skyPressed;
          }
          return TriplyColors.sky;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.disabled)
              ? TriplyColors.inkFaint
              : TriplyColors.ink;
        }),
        elevation: const WidgetStatePropertyAll(0),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        minimumSize: const WidgetStatePropertyAll(
          Size(64, TriplySizes.buttonHeight),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: TriplySpacing.lg),
        ),
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: const WidgetStatePropertyAll(TriplyType.label),
        iconSize: const WidgetStatePropertyAll(TriplyIconSize.md),
      ),
    ),
    // Secondary: white fill, soft outline.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: const WidgetStatePropertyAll(TriplyColors.surface),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.disabled)
              ? TriplyColors.inkFaint
              : TriplyColors.ink;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          return BorderSide(
            color: states.contains(WidgetState.disabled)
                ? TriplyColors.divider
                : TriplyColors.outline,
            width: 1.5,
          );
        }),
        elevation: const WidgetStatePropertyAll(0),
        minimumSize: const WidgetStatePropertyAll(
          Size(64, TriplySizes.buttonHeight),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: TriplySpacing.lg),
        ),
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: const WidgetStatePropertyAll(TriplyType.label),
        iconSize: const WidgetStatePropertyAll(TriplyIconSize.md),
      ),
    ),
    // Tertiary: links and inline actions.
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.disabled)
              ? TriplyColors.inkFaint
              : TriplyColors.skyDeep;
        }),
        minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: TriplySpacing.sm),
        ),
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: const WidgetStatePropertyAll(TriplyType.label),
      ),
    ),
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(TriplyColors.inkMuted),
        iconSize: WidgetStatePropertyAll(TriplyIconSize.md),
      ),
    ),

    // ---- Fallback snackbar --------------------------------------------
    // Auth and app feedback should use TriplyFeedback (toasts). If a plain
    // SnackBar is ever shown, it still matches the palette.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: TriplyNoticePalette.info.background,
      contentTextStyle: TriplyType.bodySm.copyWith(
        color: TriplyNoticePalette.info.text,
      ),
      elevation: 0,
      insetPadding: const EdgeInsets.all(TriplySpacing.md),
      shape: RoundedRectangleBorder(
        borderRadius: TriplyRadii.controlRadius,
        side: BorderSide(color: TriplyNoticePalette.info.border),
      ),
    ),
  );
}
