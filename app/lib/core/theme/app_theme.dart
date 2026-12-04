/// Thème QuizArena pour Flutter.
///
/// Traduit le manifeste visuel de QuizArena
/// (https://design-style-guide.quizarena.dev/) :
///
///  * **« clean terminal style »** — angles à `0`, bordures épaisses et explicites,
///    contraste élevé, boutons et liens francs ;
///  * **typographie ≥ 18px** en police [Lato] (tailles minimales du style guide) ;
///  * **paires de couleurs** clair/sombre issues de [AppColors] : on inverse la
///    paire, on ne réinvente pas de jeton.
///
/// Aucune couleur n'est définie ici : tout vient de `app_colors.dart`.
library;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Rôle sémantique → jeton, selon le mode clair/sombre.
///
/// C'est le seul endroit où l'on traduit « surface », « bordure » ou « texte
/// secondaire » en valeur concrète ; les widgets ne connaissent que ces rôles.
class _AppPalette {
  const _AppPalette(this.brightness);

  final Brightness brightness;

  bool get isLight => brightness == Brightness.light;

  Color get background =>
      isLight ? AppGray.gray05 : AppGray.gray90;
  Color get surface => isLight ? AppGray.gray00 : AppGray.gray85;
  Color get surfaceSunken =>
      isLight ? AppGray.gray10 : AppGray.gray80;
  Color get onSurface =>
      isLight ? AppGray.gray90 : AppGray.gray00;
  Color get onSurfaceMuted =>
      isLight ? AppGray.gray50 : AppGray.gray15;

  Color get appBarBackground =>
      isLight ? AppGray.gray90 : AppGray.gray85;
  Color get onAppBar => AppGray.gray00;

  /// Le jaune reste le CTA dans les deux modes ; sur fond clair on garde le
  /// jaune « accent primaire » du style guide.
  Color get primary =>
      isLight ? AppColors.primary : AppAccentPrimary.yellow;
  Color get onPrimary => AppColors.onPrimary;

  Color get outline =>
      isLight ? AppGray.gray45 : AppGray.gray75;
  Color get outlineStrong =>
      isLight ? AppGray.gray90 : AppGray.gray00;
}

abstract final class AppTheme {
  /// Thème clair — fond `gray05`, barre d'application `gray90`.
  static ThemeData light() => _build(const _AppPalette(Brightness.light));

  /// Thème sombre — même hiérarchie, paires inversées (`gray90` / `gray85`).
  static ThemeData dark() => _build(const _AppPalette(Brightness.dark));

  static ThemeData _build(_AppPalette p) {
    final isLight = p.isLight;

    final colorScheme = ColorScheme.fromSeed(
      seedColor: p.primary,
      brightness: p.brightness,
    ).copyWith(
      primary: p.primary,
      onPrimary: p.onPrimary,
      primaryContainer: p.primary,
      onPrimaryContainer: p.onPrimary,
      secondary: AppColors.link,
      onSecondary: AppColors.onLink,
      tertiary: isLight ? AppAccentSecondary.green : AppAccentPrimary.green,
      onTertiary: isLight ? AppColors.onSuccess : AppGray.gray90,
      surface: p.surface,
      onSurface: p.onSurface,
      onSurfaceVariant: p.onSurfaceMuted,
      surfaceContainerLowest: isLight ? AppGray.gray00 : AppGray.gray90,
      surfaceContainerLow: p.background,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.surface,
      surfaceContainerHighest: p.surfaceSunken,
      outline: p.outline,
      outlineVariant: p.surfaceSunken,
      error: AppColors.danger,
      onError: AppColors.onDanger,
      errorContainer: AppColors.danger,
      onErrorContainer: AppColors.onDanger,
      inverseSurface: AppColors.inverseSurface,
      onInverseSurface: AppColors.onInverseSurface,
      shadow: AppGray.gray90,
      scrim: AppGray.gray90,
    );

    final textTheme = _largeType(GoogleFonts.latoTextTheme(
      ThemeData(brightness: p.brightness).textTheme,
    ));

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.background,
      textTheme: textTheme,
      // ------------------------------------------------------------- Actions
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          disabledBackgroundColor: isLight
              ? AppGray.gray15
              : AppGray.gray75,
          disabledForegroundColor: isLight
              ? AppGray.gray45
              : AppGray.gray40,
          side: BorderSide(color: p.outlineStrong, width: 3),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 18,
          ),
          minimumSize: const Size.fromHeight(56),
          textStyle: GoogleFonts.lato(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.surface,
          foregroundColor: p.onSurface,
          side: BorderSide(color: p.outlineStrong, width: 3),
          elevation: 0,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 18,
          ),
          textStyle: GoogleFonts.lato(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.link,
          side: BorderSide(color: p.outline, width: 3),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 18,
          ),
          textStyle: GoogleFonts.lato(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.link,
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          textStyle: GoogleFonts.lato(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      // ------------------------------------------------------- Barre d'appli
      appBarTheme: AppBarTheme(
        backgroundColor: p.appBarBackground,
        foregroundColor: p.onAppBar,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: p.onAppBar),
        titleTextStyle: GoogleFonts.lato(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: p.onAppBar,
        ),
      ),
      // ------------------------------------------------------------- Champs
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 20,
        ),
        labelStyle: GoogleFonts.lato(
          fontSize: 18,
          color: p.onSurfaceMuted,
        ),
        hintStyle: GoogleFonts.lato(
          fontSize: 18,
          color: p.onSurfaceMuted,
        ),
        errorStyle: GoogleFonts.lato(fontSize: 16, color: AppColors.danger),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: p.outline, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: p.outline, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: AppColors.link, width: 3),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: AppColors.danger, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: AppColors.danger, width: 3),
        ),
      ),
      // ----------------------------------------------------------- Surfaces
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: p.outline, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(width: 3),
        ),
        titleTextStyle: GoogleFonts.lato(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: p.onSurface,
        ),
        contentTextStyle: GoogleFonts.lato(
          fontSize: 18,
          color: p.onSurface,
        ),
      ),
      listTileTheme: ListTileThemeData(
        tileColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 8,
        ),
        titleTextStyle: GoogleFonts.lato(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: p.onSurface,
        ),
        subtitleTextStyle: GoogleFonts.lato(
          fontSize: 16,
          color: p.onSurfaceMuted,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.outline,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.inverseSurface,
        contentTextStyle: GoogleFonts.lato(
          fontSize: 18,
          color: AppColors.onInverseSurface,
        ),
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.primary,
        foregroundColor: p.onPrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: p.outlineStrong, width: 3),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primary,
        linearMinHeight: 8,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        side: BorderSide(color: p.outline, width: 1.5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
        ),
        labelStyle: GoogleFonts.lato(fontSize: 16, color: p.onSurface),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.onSurface,
        unselectedLabelColor: p.onSurfaceMuted,
        labelStyle: GoogleFonts.lato(
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: GoogleFonts.lato(fontSize: 18),
        indicatorColor: p.primary,
        indicatorSize: TabBarIndicatorSize.label,
      ),
      splashFactory: InkSparkle.splashFactory,
    );
  }

  /// Style guide : « large fonts (minimum 18px) to ensure readability and
  /// typographical hierarchy ». On relève les tailles Material par défaut
  /// (14/16px) sans toucher aux graisses déjà correctes.
  static TextTheme _largeType(TextTheme base) => base.copyWith(
    displayLarge: base.displayLarge?.copyWith(fontSize: 56),
    headlineLarge: base.headlineLarge?.copyWith(
      fontSize: 34,
      fontWeight: FontWeight.w700,
    ),
    headlineMedium: base.headlineMedium?.copyWith(
      fontSize: 28,
      fontWeight: FontWeight.w700,
    ),
    titleLarge: base.titleLarge?.copyWith(
      fontSize: 24,
      fontWeight: FontWeight.w700,
    ),
    titleMedium: base.titleMedium?.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w600,
    ),
    titleSmall: base.titleSmall?.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w600,
    ),
    bodyLarge: base.bodyLarge?.copyWith(fontSize: 18),
    bodyMedium: base.bodyMedium?.copyWith(fontSize: 18),
    bodySmall: base.bodySmall?.copyWith(fontSize: 16),
    labelLarge: base.labelLarge?.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w700,
    ),
    labelMedium: base.labelMedium?.copyWith(fontSize: 16),
    labelSmall: base.labelSmall?.copyWith(fontSize: 14),
  );
}
