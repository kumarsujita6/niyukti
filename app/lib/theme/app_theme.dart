import 'package:material_ui/material_ui.dart';

class AppTheme {
  AppTheme._();

  // Pitch-black AMOLED palette
  static const Color amoledBlack = Color(0xFF000000);
  static const Color amoledSurfaceLow = Color(0xFF0A0B0E);
  static const Color amoledCard = Color(0xFF0D0E13);
  static const Color amoledCardElevated = Color(0xFF15171F);
  static const Color amoledBorder = Color(0xFF1F222D);

  // Light palette
  static const Color lightBackground = Color(0xFFF6F7FB);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightSurfaceContainer = Color(0xFFECEFF6);
  static const Color lightBorder = Color(0xFFE1E5EF);

  static ThemeData darkAmoled() {
    const scheme = ColorScheme.dark(
      primary: Color(0xFF60A5FA),
      onPrimary: Color(0xFF04172D),
      primaryContainer: Color(0xFF13294B),
      onPrimaryContainer: Color(0xFFD6E6FF),
      secondary: Color(0xFF34D399),
      onSecondary: Color(0xFF032318),
      secondaryContainer: Color(0xFF0B2E23),
      onSecondaryContainer: Color(0xFFA7F3D0),
      tertiary: Color(0xFFFBBF24),
      onTertiary: Color(0xFF2B1B00),
      error: Color(0xFFF87171),
      onError: Color(0xFF2B0707),
      surface: amoledBlack,
      onSurface: Color(0xFFF3F4F6),
      surfaceContainerLowest: amoledBlack,
      surfaceContainerLow: amoledSurfaceLow,
      surfaceContainer: amoledCard,
      surfaceContainerHigh: amoledCardElevated,
      surfaceContainerHighest: Color(0xFF1D202A),
      onSurfaceVariant: Color(0xFF9CA3AF),
      outline: Color(0xFF303443),
      outlineVariant: amoledBorder,
    );

    return _baseTheme(
      scheme: scheme,
      scaffoldBg: amoledBlack,
      cardColor: amoledCard,
      borderColor: amoledBorder,
      navBg: const Color(0xFF050508),
    );
  }

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: Color(0xFF1D4ED8),
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFDBEAFE),
      onPrimaryContainer: Color(0xFF0F2B6B),
      secondary: Color(0xFF059669),
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFD1FAE5),
      onSecondaryContainer: Color(0xFF064E3B),
      tertiary: Color(0xFFD97706),
      onTertiary: Colors.white,
      error: Color(0xFFDC2626),
      onError: Colors.white,
      surface: lightCard,
      onSurface: Color(0xFF111827),
      surfaceContainerLowest: lightCard,
      surfaceContainerLow: Color(0xFFF9FAFC),
      surfaceContainer: lightSurfaceContainer,
      surfaceContainerHigh: Color(0xFFE5E9F2),
      surfaceContainerHighest: Color(0xFFD9DFEC),
      onSurfaceVariant: Color(0xFF4B5563),
      outline: Color(0xFF9CA3AF),
      outlineVariant: lightBorder,
    );

    return _baseTheme(
      scheme: scheme,
      scaffoldBg: lightBackground,
      cardColor: lightCard,
      borderColor: lightBorder,
      navBg: lightCard,
    );
  }

  static ThemeData _baseTheme({
    required ColorScheme scheme,
    required Color scaffoldBg,
    required Color cardColor,
    required Color borderColor,
    required Color navBg,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      canvasColor: scaffoldBg,
      dividerColor: borderColor,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borderColor, width: 1),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? amoledCardElevated : lightSurfaceContainer,
        selectedColor: scheme.primaryContainer,
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: navBg,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
            size: 22,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? amoledCard : lightCard,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF1A1D26) : const Color(0xFF1F2937),
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static Color categoryColor(String category, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    switch (category.toLowerCase()) {
      case 'admit':
      case 'exam_date':
        // Red / Coral
        return isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48);
      case 'vacancy':
        // Emerald / Green
        return isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
      case 'result':
        // Blue
        return isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
      case 'key':
        // Indigo
        return isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5);
      case 'corrigendum':
      case 'extension':
        // Amber
        return isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
      default:
        return isDark ? const Color(0xFF9CA3AF) : const Color(0xFF4B5563);
    }
  }

  /// Accent strip color matching v2.0.0 Exam Tracker visual hierarchy.
  static Color noticeAccentColor({
    required String category,
    required bool isCorrigendum,
    required Brightness brightness,
  }) {
    if (isCorrigendum) {
      return brightness == Brightness.dark
          ? const Color(0xFFFBBF24)
          : const Color(0xFFD97706);
    }
    return categoryColor(category, brightness);
  }

  static Color boardColor(String board, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    switch (board.toLowerCase()) {
      case 'ssc':
        return isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
      case 'opsc':
        return isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
      case 'ossc':
        return isDark ? const Color(0xFFC084FC) : const Color(0xFF7E22CE);
      case 'osssc':
        return isDark ? const Color(0xFFFB923C) : const Color(0xFFC2410C);
      default:
        return isDark ? const Color(0xFF818CF8) : const Color(0xFF4338CA);
    }
  }
}
