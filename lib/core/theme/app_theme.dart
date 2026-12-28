import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:komodo_go/core/theme/app_page_transitions.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:material_ui/material_ui.dart';

/// App theme configuration.
class AppTheme {
  AppTheme._();

  static const Color _surfaceTint = Colors.transparent;

  static Color _onColor(Color background) {
    final brightness = ThemeData.estimateBrightnessForColor(background);
    return brightness == Brightness.dark ? Colors.white : Colors.black;
  }

  // Neutral surfaces like the Komodo web UI, so state colors carry the page.
  static ColorScheme _lightScheme() {
    final base = ColorScheme.fromSeed(seedColor: AppTokens.brandPrimary);

    return base.copyWith(
      primary: AppTokens.brandPrimary,
      onPrimary: _onColor(AppTokens.brandPrimary),
      secondary: AppTokens.brandSecondary,
      onSecondary: _onColor(AppTokens.brandSecondary),
      error: base.statusCritical,
      onError: Colors.white,
      errorContainer: const Color(0xFFFBE0E8),
      onErrorContainer: base.statusCritical,
      surface: const Color(0xFFF8F9FA),
      surfaceDim: const Color(0xFFE4E6E8),
      surfaceBright: Colors.white,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: const Color(0xFFF1F3F5),
      surfaceContainerHigh: const Color(0xFFEEF0F1),
      surfaceContainerHighest: const Color(0xFFE9EBED),
      onSurface: const Color(0xFF0B0C0E),
      onSurfaceVariant: const Color(0xFF5C636A),
      outline: const Color(0xFF8A9097),
      outlineVariant: const Color(0xFFDCDEE0),
    );
  }

  static ColorScheme _darkScheme() {
    final base = ColorScheme.fromSeed(
      seedColor: AppTokens.brandPrimary,
      brightness: Brightness.dark,
    );

    const primary = AppTokens.brandPrimaryDark;
    const secondary = AppTokens.brandSecondary;

    return base.copyWith(
      primary: primary,
      onPrimary: const Color(0xFF00281A),
      secondary: secondary,
      onSecondary: _onColor(secondary),
      error: base.statusCritical,
      onError: const Color(0xFF3B0011),
      errorContainer: const Color(0xFF351020),
      onErrorContainer: base.statusCritical,
      surface: const Color(0xFF0F1115),
      surfaceDim: const Color(0xFF0B0D10),
      surfaceBright: const Color(0xFF2B2E33),
      surfaceContainerLowest: const Color(0xFF0B0D10),
      surfaceContainerLow: const Color(0xFF15171B),
      surfaceContainer: const Color(0xFF15171B),
      surfaceContainerHigh: const Color(0xFF1C1F24),
      surfaceContainerHighest: const Color(0xFF22252A),
      onSurface: Colors.white,
      onSurfaceVariant: const Color(0xFFA0A4AA),
      outline: const Color(0xFF6B7077),
      outlineVariant: const Color(0xFF2B2E33),
    );
  }

  static ThemeData _themeFor(ColorScheme colorScheme) {
    final radius = BorderRadius.circular(AppTokens.radiusMd);
    final cardShape = RoundedRectangleBorder(borderRadius: radius);
    final controlShape = RoundedRectangleBorder(borderRadius: radius);
    final isDark = colorScheme.brightness == Brightness.dark;

    final scaffoldSurface = colorScheme.surface;
    final cardSurface = colorScheme.surfaceContainerLow;

    return ThemeData(
      useMaterial3: true,
      brightness: colorScheme.brightness,
      colorScheme: colorScheme,
      cupertinoOverrideTheme: CupertinoThemeData(
        primaryColor: isDark ? colorScheme.secondary : colorScheme.primary,
        applyThemeToAll: true,
      ),
      typography: Typography.material2021(platform: defaultTargetPlatform),
      fontFamily: kIsWeb ? AppTokens.systemFontStack : null,
      scaffoldBackgroundColor: scaffoldSurface,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const AppPageTransitionsBuilder(),
        },
      ),
      iconTheme: IconThemeData(color: colorScheme.onSurfaceVariant),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scaffoldSurface,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: _surfaceTint,
      ),
      cardTheme: CardThemeData(
        color: cardSurface,
        elevation: 0,
        surfaceTintColor: _surfaceTint,
        shape: cardShape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: _surfaceTint,
        shape: controlShape,
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surface,
        modalBackgroundColor: colorScheme.surface,
        surfaceTintColor: _surfaceTint,
        shape: controlShape,
        elevation: 0,
        // Centered, phone-width sheets on wide windows.
        constraints: const BoxConstraints(maxWidth: 640),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark
            ? colorScheme.surfaceContainerHigh.withValues(alpha: 0.985)
            : colorScheme.surface,
        elevation: 12,
        shadowColor: Colors.black.withValues(
          alpha: isDark ? 0.38 : 0.20,
        ),
        surfaceTintColor: _surfaceTint,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd + 4),
        ),
        textStyle: TextStyle(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: TextStyle(color: colorScheme.onInverseSurface),
        shape: controlShape,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colorScheme.onSurfaceVariant,
        textColor: colorScheme.onSurface,
        selectedColor: colorScheme.primary,
      ),
      chipTheme: const ChipThemeData(
        side: BorderSide.none,
        shape: StadiumBorder(),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surfaceContainerLow,
        surfaceTintColor: _surfaceTint,
        indicatorColor: colorScheme.primary.withValues(alpha: 0.12),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final color = states.contains(WidgetState.selected)
              ? colorScheme.primary
              : colorScheme.onSurfaceVariant;
          return IconThemeData(color: color);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final color = states.contains(WidgetState.selected)
              ? colorScheme.onSurface
              : colorScheme.onSurfaceVariant;
          return TextStyle(color: color, fontWeight: FontWeight.w600);
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerLow,
        labelStyle: TextStyle(color: colorScheme.onSurfaceVariant),
        floatingLabelStyle: TextStyle(
          color: isDark ? colorScheme.secondary : colorScheme.primary,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        helperMaxLines: 4,
        errorMaxLines: 4,
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(
            color: colorScheme.outlineVariant,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(
            color: colorScheme.outlineVariant,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(
            color: isDark ? colorScheme.secondary : colorScheme.primary,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colorScheme.error, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: radius),
          elevation: 0,
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: radius),
          foregroundColor: colorScheme.primary,
          side: BorderSide(color: colorScheme.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.primary,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? null
              : colorScheme.outlineVariant,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? null
              : states.contains(WidgetState.selected)
              ? colorScheme.primary
              : colorScheme.surfaceContainerHighest,
        ),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? null
              : states.contains(WidgetState.selected)
              ? colorScheme.onPrimary
              : colorScheme.onSurfaceVariant,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: colorScheme.outline),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? null
              : states.contains(WidgetState.selected)
              ? colorScheme.primary
              : Colors.transparent,
        ),
        checkColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? null
              : colorScheme.onPrimary,
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? null
              : states.contains(WidgetState.selected)
              ? colorScheme.primary
              : colorScheme.onSurfaceVariant,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colorScheme.primary,
        linearTrackColor: colorScheme.surfaceContainerHighest,
        circularTrackColor: colorScheme.surfaceContainerHighest,
      ),
    );
  }

  static final Map<TargetPlatform, ThemeData> _lightThemeCache = {};
  static final Map<TargetPlatform, ThemeData> _darkThemeCache = {};

  static ThemeData get lightTheme => _lightThemeCache.putIfAbsent(
    defaultTargetPlatform,
    () => _themeFor(_lightScheme()),
  );

  static ThemeData get darkTheme => _darkThemeCache.putIfAbsent(
    defaultTargetPlatform,
    () => _themeFor(_darkScheme()),
  );
}
