import 'package:material_ui/material_ui.dart';

/// Triply design tokens.
///
/// Every colour, size, radius and duration used by the UI comes from here.
/// Screens should never hard-code these values; if something is missing,
/// add a token instead.
const String kTriplyFontFamily = 'PlusJakartaSans';

/// Pastel palette. Text colours are chosen to stay above WCAG AA contrast
/// on both [canvas] and [surface].
abstract final class TriplyColors {
  // Surfaces
  static const canvas = Color(0xFFEEF6FB); // app background (sky mist)
  static const surface = Color(0xFFFFFFFF); // fields, sheets, cards
  static const outline = Color(0xFFA8C2D5); // field borders
  static const divider = Color(0xFFD5E4EF);

  // Brand
  static const sky = Color(0xFFA9D1EF); // primary button fill
  static const skyPressed = Color(0xFF93C3E8);
  static const skyDisabled = Color(0xFFDCE8F1);
  static const skyDeep = Color(0xFF34607F); // links, focus ring, spinners
  static const skyTint = Color(0xFFDDEFF8); // selected chips, tinted surfaces
  static const navy = Color(
    0xFF18364D,
  ); // deep navy: camera surface, nav accents
  static const peach = Color(0xFFFFDFCB); // warm accent (decorative only)

  // Text
  static const ink = Color(0xFF1F3347);
  static const inkMuted = Color(0xFF4F6475);
  static const inkFaint = Color(0xFF6F8394); // hints, disabled text

  // Field-level error text (stronger than the toast accent so it stays
  // readable on the canvas).
  static const fieldError = Color(0xFFA93F40);

  // Decorative scene colours (login backdrop).
  static const cloud = Color(0xFFFFFFFF);
  static const plane = Color(0xFF9CC3E0);
}

/// Triply brand identity colours: logo, launcher icon and splash screen.
/// These match `assets/branding/` and the Android `ic_launcher_background`.
abstract final class TriplyBrandColors {
  static const navy = Color(0xFF0A2250); // primary brand navy
  static const navyDeep = Color(0xFF061636); // splash gradient end
  static const electric = Color(0xFF2D8CFF); // electric blue accent
  static const white = Color(0xFFFFFFFF);
}

/// Colours for one kind of notification (toast or inline message).
class TriplyNoticeColors {
  const TriplyNoticeColors({
    required this.background,
    required this.border,
    required this.iconBackground,
    required this.icon,
    required this.text,
  });

  final Color background;
  final Color border;
  final Color iconBackground;
  final Color icon;
  final Color text;
}

abstract final class TriplyNoticePalette {
  static const success = TriplyNoticeColors(
    background: Color(0xFFE3F5EB),
    border: Color(0xFFBFE3CF),
    iconBackground: Color(0xFFC7EBD7),
    icon: Color(0xFF2F7D5B),
    text: Color(0xFF1B4B38),
  );
  static const error = TriplyNoticeColors(
    background: Color(0xFFFCE8E7),
    border: Color(0xFFF2C6C4),
    iconBackground: Color(0xFFF7D2D0),
    icon: Color(0xFFB24A4A),
    text: Color(0xFF6B2527),
  );
  static const warning = TriplyNoticeColors(
    background: Color(0xFFFFF2D6),
    border: Color(0xFFF1DAA3),
    iconBackground: Color(0xFFFAE3AC),
    icon: Color(0xFFA8741A),
    text: Color(0xFF5C4210),
  );
  static const info = TriplyNoticeColors(
    background: Color(0xFFE2F0FA),
    border: Color(0xFFBBD8EC),
    iconBackground: Color(0xFFC8E1F3),
    icon: Color(0xFF3A7BA8),
    text: Color(0xFF1F4562),
  );
}

/// 4-pt spacing scale.
abstract final class TriplySpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Horizontal page gutter for full-screen content.
  static const double pageGutter = 24;

  /// Content never grows wider than this (tablets, landscape).
  static const double maxContentWidth = 420;
}

/// Corner radii. Controls (buttons, fields, toasts) share one radius so they
/// always look related.
abstract final class TriplyRadii {
  static const double control = 16;
  static const double card = 28;
  static const double chip = 999;

  static BorderRadius get controlRadius => BorderRadius.circular(control);
  static BorderRadius get cardRadius => BorderRadius.circular(card);
}

/// Soft, sky-tinted shadows shared by raised surfaces.
abstract final class TriplyShadows {
  /// Resting surfaces such as result cards and the camera preview.
  static const card = <BoxShadow>[
    BoxShadow(color: Color(0x1434607F), blurRadius: 18, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x0A34607F), blurRadius: 4, offset: Offset(0, 1)),
  ];

  /// Floating chrome such as the bottom navigation.
  static const floating = <BoxShadow>[
    BoxShadow(color: Color(0x2434607F), blurRadius: 28, offset: Offset(0, 10)),
    BoxShadow(color: Color(0x1234607F), blurRadius: 6, offset: Offset(0, 2)),
  ];
}

/// Icon sizes. Icons are always the rounded or outlined Material variants.
abstract final class TriplyIconSize {
  static const double sm = 18;
  static const double md = 22;
  static const double lg = 28;
  static const double hero = 56;
}

/// Shared control dimensions.
abstract final class TriplySizes {
  static const double buttonHeight = 52;
  static const double minTapTarget = 48;
}

/// Motion. Use [TriplyMotion.of] so animations collapse when the user has
/// asked the OS to reduce motion.
abstract final class TriplyMotion {
  static const quick = Duration(milliseconds: 200);
  static const standard = Duration(milliseconds: 280);
  static const Curve curve = Curves.easeOutCubic;

  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// [d] normally, [Duration.zero] when reduced motion is on.
  static Duration of(BuildContext context, [Duration d = standard]) =>
      reduced(context) ? Duration.zero : d;
}

/// Type scale. Material text styles are mapped onto these in the theme, so
/// widgets should use `Theme.of(context).textTheme` rather than raw sizes.
///
///   display  32/40 bold      wordmark
///   headline 26/32 bold      screen titles          -> headlineMedium
///   title    18/24 semibold  section titles, toasts -> titleMedium
///   body     16/24 regular   inputs, paragraphs     -> bodyLarge
///   bodySm   14/20 regular   default text           -> bodyMedium
///            (use `inkMuted` via copyWith for secondary text)
///   caption  12.5/18 medium  helper & error text    -> bodySmall
///   label    15/20 semibold  buttons                -> labelLarge
abstract final class TriplyType {
  static const display = TextStyle(
    fontFamily: kTriplyFontFamily,
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: TriplyColors.ink,
  );
  static const headline = TextStyle(
    fontFamily: kTriplyFontFamily,
    fontSize: 26,
    height: 32 / 26,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: TriplyColors.ink,
  );
  static const title = TextStyle(
    fontFamily: kTriplyFontFamily,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w600,
    color: TriplyColors.ink,
  );
  static const body = TextStyle(
    fontFamily: kTriplyFontFamily,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    color: TriplyColors.ink,
  );
  static const bodySm = TextStyle(
    fontFamily: kTriplyFontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    color: TriplyColors.ink,
  );
  static const caption = TextStyle(
    fontFamily: kTriplyFontFamily,
    fontSize: 12.5,
    height: 18 / 12.5,
    fontWeight: FontWeight.w500,
    color: TriplyColors.inkMuted,
  );
  static const label = TextStyle(
    fontFamily: kTriplyFontFamily,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
    color: TriplyColors.ink,
  );
}
