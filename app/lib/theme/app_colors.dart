import 'package:flutter/material.dart';

/// Global color token system following the 60-30-10 architecture rule.
///
/// 60% — Dominant Neutrals  : canvas, card backgrounds, structural surfaces
/// 30% — Secondary Structure : text, borders, dividers, inactive icons
/// 10% — Accent Callouts     : CTAs, active states, branded highlights
///
/// Never reference raw hex values outside this file.
/// Screens / widgets import AppColors and reference named tokens.
class AppColors {
  AppColors._();

  // ─────────────────────────────────────────────────────────────────
  // BRAND (10% accent)
  // ─────────────────────────────────────────────────────────────────

  /// Filter chip accent — vibrant orange.
  /// Use for: selected FilterChip background/border, HawkerDropChip active state.
  static const Color chipAccent = Color(0xFFFF6B35);
  static const Color onChipAccent = Color(0xFFFFFFFF);
  static const Color chipAccentSplash = Color(0x33FF6B35); // 20% alpha

  /// Primary brand — Singapore red (refined, deep, not harsh).
  /// Use for: FAB, active nav, primary buttons, links, brand mark.
  static const Color primary = Color(0xFFC62828);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFFFDAD6); // tinted bg
  static const Color onPrimaryContainer = Color(0xFF410002);

  /// Secondary accent — warm amber / chili heat (street-food energy).
  /// Use for: FAB secondary, badges, price tags, secondary CTAs.
  static const Color secondary = Color(0xFFBF360C);
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color secondaryContainer = Color(0xFFFFDCC9);
  static const Color onSecondaryContainer = Color(0xFF330E00);

  /// Tertiary — market green (fresh, produce, positive).
  /// Use for: success states, confirmations, "open" indicators.
  static const Color tertiary = Color(0xFF2E7D32);
  static const Color onTertiary = Color(0xFFFFFFFF);
  static const Color tertiaryContainer = Color(0xFFC8E6C9);
  static const Color onTertiaryContainer = Color(0xFF003506);

  // ─────────────────────────────────────────────────────────────────
  // NEUTRAL CANVAS (60% dominant)
  // ─────────────────────────────────────────────────────────────────

  /// Off-white canvas — base layer under scrollable content and filter bars.
  /// Matches the filter bar background (#F5F5F5) for a unified look.
  static const Color background = Color(0xFFF5F5F5);

  /// Pure white — cards, sheets, menus, dialogs.
  static const Color surface = Color(0xFFFFFFFF);

  /// Lightly tinted — chip backgrounds, secondary cards, input fills.
  static const Color surfaceContainer = Color(0xFFF2F0EC);

  /// Slightly deeper tint — pressed states, active chip backgrounds.
  static const Color surfaceContainerHigh = Color(0xFFEAE8E3);

  // ─────────────────────────────────────────────────────────────────
  // SECONDARY STRUCTURE (30% structural)
  // ─────────────────────────────────────────────────────────────────

  /// Near-black warm — primary body text, headings.
  static const Color onSurface = Color(0xFF1A1917);

  /// Warm medium-gray — secondary text, placeholders, inactive icons.
  static const Color onSurfaceVariant = Color(0xFF6B6560);

  /// Warm gray — card borders, input borders, dividers.
  static const Color outline = Color(0xFFCCC8C2);

  /// Subtle warm — hairline dividers, separator lines.
  static const Color outlineVariant = Color(0xFFE5E2DC);

  // ─────────────────────────────────────────────────────────────────
  // SEMANTIC / INTENT (system messages — brand-independent)
  // ─────────────────────────────────────────────────────────────────

  /// Error — failed operations, destructive actions, warnings.
  static const Color error = Color(0xFFBA1A1A);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color onErrorContainer = Color(0xFF410002);

  /// Success — confirmed payments, complete actions, verified states.
  static const Color success = Color(0xFF2E7D32);
  static const Color onSuccess = Color(0xFFFFFFFF);
  static const Color successContainer = Color(0xFFC8E6C9);
  static const Color onSuccessContainer = Color(0xFF003506);

  /// Warning — non-blocking alerts, renovation notices, processing.
  static const Color warning = Color(0xFFE65100);
  static const Color onWarning = Color(0xFFFFFFFF);
  static const Color warningContainer = Color(0xFFFFE0CC);
  static const Color onWarningContainer = Color(0xFF330E00);

  /// Info — tooltips, non-critical notices, contextual help.
  static const Color info = Color(0xFF1565C0);
  static const Color onInfo = Color(0xFFFFFFFF);
  static const Color infoContainer = Color(0xFFDBEAFE);
  static const Color onInfoContainer = Color(0xFF003087);

  // ─────────────────────────────────────────────────────────────────
  // DOMAIN — SAFE food-safety grade palette
  // These are permanent semantic assignments for SFA grade badges.
  // ─────────────────────────────────────────────────────────────────

  static const Color gradeA = Color(0xFF2E7D32);   // Excellent  (green)
  static const Color gradeB = Color(0xFFE65100);   // Good       (amber)
  static const Color gradeC = Color(0xFFC62828);   // Adequate   (red)
  static const Color gradeSB = Color(0xFF00695C);  // Specialist (teal)
  static const Color gradeNone = Color(0xFF78716C); // Ungraded  (warm gray)

  // ─────────────────────────────────────────────────────────────────
  // DARK THEME OVERRIDES
  // ─────────────────────────────────────────────────────────────────

  static const Color darkBackground = Color(0xFF18171A);
  static const Color darkSurface = Color(0xFF211F24);
  static const Color darkSurfaceContainer = Color(0xFF2B2930);
  static const Color darkOnSurface = Color(0xFFEDE4E3);
  static const Color darkOnSurfaceVariant = Color(0xFFB5ADAC);
  static const Color darkOutline = Color(0xFF504946);
  static const Color darkOutlineVariant = Color(0xFF3A3330);

  static const Color darkPrimary = Color(0xFFFFB4AB);
  static const Color darkOnPrimary = Color(0xFF690003);
  static const Color darkPrimaryContainer = Color(0xFF93000A);
  static const Color darkOnPrimaryContainer = Color(0xFFFFDAD6);

  static const Color darkSecondary = Color(0xFFFFB4A0);
  static const Color darkOnSecondary = Color(0xFF5C1600);
  static const Color darkSecondaryContainer = Color(0xFF832000);
  static const Color darkOnSecondaryContainer = Color(0xFFFFDCC9);

  // ─────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────

  /// Returns the correct SAFE grade color for an accent strip or badge.
  static Color forGrade(String? grade) => switch (grade?.toUpperCase()) {
        'A' => gradeA,
        'B' => gradeB,
        'C' => gradeC,
        'SB' => gradeSB,
        _ => gradeNone,
      };

  /// Light ColorScheme built from these tokens (used in ThemeData).
  static ColorScheme get lightScheme => ColorScheme.fromSeed(
        seedColor: primary,
        brightness: Brightness.light,
      ).copyWith(
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: primaryContainer,
        onPrimaryContainer: onPrimaryContainer,
        secondary: secondary,
        onSecondary: onSecondary,
        secondaryContainer: secondaryContainer,
        onSecondaryContainer: onSecondaryContainer,
        tertiary: tertiary,
        onTertiary: onTertiary,
        tertiaryContainer: tertiaryContainer,
        onTertiaryContainer: onTertiaryContainer,
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        surface: surface,
        onSurface: onSurface,
        onSurfaceVariant: onSurfaceVariant,
        outline: outline,
        outlineVariant: outlineVariant,
        surfaceTint: primary,
      );

  /// Dark ColorScheme built from these tokens (used in ThemeData).
  static ColorScheme get darkScheme => ColorScheme.fromSeed(
        seedColor: primary,
        brightness: Brightness.dark,
      ).copyWith(
        primary: darkPrimary,
        onPrimary: darkOnPrimary,
        primaryContainer: darkPrimaryContainer,
        onPrimaryContainer: darkOnPrimaryContainer,
        secondary: darkSecondary,
        onSecondary: darkOnSecondary,
        secondaryContainer: darkSecondaryContainer,
        onSecondaryContainer: darkOnSecondaryContainer,
        surface: darkSurface,
        onSurface: darkOnSurface,
        onSurfaceVariant: darkOnSurfaceVariant,
        outline: darkOutline,
        outlineVariant: darkOutlineVariant,
        surfaceTint: darkPrimary,
      );
}
