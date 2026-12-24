import 'package:flutter/material.dart';

/// Thème Material 3 de NexaBrowser.
///
/// Surfaces neutres (gris à peine teintés) et contours fins plutôt que des
/// ombres ; l'indigo de la famille « Nexa » est réservé à ce qui compte :
/// action principale, sélection, bloqueur de publicités.
class AppTheme {
  AppTheme._();

  /// Couleur de marque commune à la famille « Nexa » (icône, NexaFiles).
  static const Color brand = Color(0xFF6366F1);

  static final ThemeData _light = _build(Brightness.light);
  static final ThemeData _dark = _build(Brightness.dark);

  static ThemeData light() => _light;

  /// Thème sombre ; sert aussi aux onglets privés, quel que soit le thème du téléphone.
  static ThemeData dark() => _dark;

  /// Chiffres à chasse fixe : les compteurs ne « dansent » pas en changeant.
  static const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];

  /// Couleurs des initiales des raccourcis : une par site, toujours la même.
  static Color monogramColor(String key, Brightness brightness) {
    final List<Color> palette = _monogramPalette(brightness);
    int hash = 0;
    for (final int unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }

  /// Couleur d'un groupe d'onglets (même palette que les initiales des sites).
  static Color groupColor(int index, Brightness brightness) =>
      _monogramPalette(brightness)[index % _monogramPalette(brightness).length];

  /// Fond de l'accueil et de l'écran des onglets : une lueur violette radiale
  /// qui part du haut à gauche et se fond dans la couleur de fond.
  static Gradient backgroundGradient(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    return RadialGradient(
      center: const Alignment(-0.7, -1.05),
      radius: 1.45,
      colors: dark
          ? const [Color(0xFF4B3A8F), Color(0xFF2E2847), Color(0xFF1C1B24)]
          : const [Color(0xFFCDBFFF), Color(0xFFE6DEFE), Color(0xFFFAFAFB)],
      stops: const [0, 0.45, 1],
    );
  }

  static List<Color> _monogramPalette(Brightness brightness) {
    const List<Color> light = [
      Color(0xFF4F46E5), // indigo
      Color(0xFF0F766E), // sarcelle
      Color(0xFFB45309), // ambre
      Color(0xFFBE123C), // rose
      Color(0xFF15803D), // vert
      Color(0xFF6D28D9), // violet
    ];
    const List<Color> dark = [
      Color(0xFFA5B4FC),
      Color(0xFF5EEAD4),
      Color(0xFFFCD34D),
      Color(0xFFFDA4AF),
      Color(0xFF86EFAC),
      Color(0xFFC4B5FD),
    ];
    return brightness == Brightness.dark ? dark : light;
  }

  static ThemeData _build(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: brand,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.neutral,
    ).copyWith(
      primary: dark ? const Color(0xFFA5B4FC) : const Color(0xFF4F46E5),
      onPrimary: dark ? const Color(0xFF1E1B4B) : Colors.white,
      primaryContainer: dark ? const Color(0xFF312E81) : const Color(0xFFE0E7FF),
      onPrimaryContainer: dark ? const Color(0xFFE0E7FF) : const Color(0xFF1E1B4B),
      secondaryContainer: dark ? const Color(0xFF2E2D45) : const Color(0xFFE4E5F4),
      onSecondaryContainer: dark ? const Color(0xFFE0E7FF) : const Color(0xFF1E1B4B),
      surfaceTint: Colors.transparent,
      // Clair : gris neutres. Sombre : anthracite légèrement violet, pas noir
      surface: dark ? const Color(0xFF1C1B24) : const Color(0xFFFAFAFB),
      surfaceDim: dark ? const Color(0xFF17161E) : const Color(0xFFDCDCE0),
      surfaceBright: dark ? const Color(0xFF3B3947) : const Color(0xFFFAFAFB),
      surfaceContainerLowest: dark ? const Color(0xFF17161E) : Colors.white,
      surfaceContainerLow: dark ? const Color(0xFF22212B) : const Color(0xFFF4F4F6),
      surfaceContainer: dark ? const Color(0xFF272630) : const Color(0xFFEFEFF2),
      surfaceContainerHigh: dark ? const Color(0xFF2E2D38) : const Color(0xFFE9E9ED),
      surfaceContainerHighest: dark ? const Color(0xFF373542) : const Color(0xFFE3E3E8),
      onSurface: dark ? const Color(0xFFEDECF3) : const Color(0xFF18181B),
      onSurfaceVariant: dark ? const Color(0xFFB6B4C4) : const Color(0xFF52525B),
      outline: dark ? const Color(0xFF7D7A8C) : const Color(0xFF8E8E96),
      outlineVariant: dark ? const Color(0xFF423F50) : const Color(0xFFD9D9DE),
      inverseSurface: dark ? const Color(0xFFECECEF) : const Color(0xFF27272A),
      onInverseSurface: dark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
    );

    final RoundedRectangleBorder card = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: scheme.outlineVariant),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: card,
      ),
      bottomAppBarTheme: BottomAppBarThemeData(
        color: scheme.surfaceContainer,
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        dragHandleColor: scheme.outline,
        showDragHandle: true,
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        highlightElevation: 4,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        isDense: true,
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.3),
        selectionHandleColor: scheme.primary,
      ),
    );
  }
}
