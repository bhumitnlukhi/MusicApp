import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../state/accent_controller.dart';
import '../../state/theme_mode_controller.dart';
import '../../ui/widgets/motion.dart';

/// Brand colors: deep plum surfaces, one warm orange for actions, and the
/// five ribbon colors taken from the logo.
class AppColors {
  AppColors._();

  static const primary = Color(0xFFFF8F52);

  /// Text and icons on top of [primary].
  static const onPrimary = Color(0xFF2A0F02);

  static const ink = Color(0xFF140A1C);
  static const inkSurface = Color(0xFF22132E);
  static const inkRaised = Color(0xFF2D1A3B);
  static const inkBorder = Color(0xFF4F4257);
  static const cream = Color(0xFFFBF1E8);
  static const mutedOnInk = Color(0xFFCBBBD6);

  static const paper = Color(0xFFFAF6FB);
  static const paperSurface = Color(0xFFFFFFFF);
  static const paperRaised = Color(0xFFF1EAF4);
  static const paperBorder = Color(0xFFD2C1DA);
  static const plum = Color(0xFF1E0F29);
  static const mutedOnPaper = Color(0xFF65516F);

  /// Orange that is readable as text on light surfaces.
  static const primaryOnPaper = Color(0xFFA83E00);

  /// The logo ribbon, left to right.
  static const ribbon = [
    Color(0xFFFC914F),
    Color(0xFFFC3B76),
    Color(0xFFC828EB),
    Color(0xFF825AFF),
    Color(0xFF5C8CFF),
  ];
}

/// Colors that flip between the dark and light screens. Read with
/// `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.bg,
    required this.fg,
    required this.muted,
    required this.surface,
    required this.raised,
    required this.border,
    required this.edge,
    required this.glass,
    required this.glassBorder,
    required this.accentText,
    required this.error,
    required this.ok,
    required this.isDark,
    this.accent = AppColors.primary,
    this.onAccent = AppColors.onPrimary,
    this.accentDeep = AppColors.inkRaised,
    this.glow = const Color(0xFFFC3B76),
    this.energy = 0.5,
  });

  final Color bg;
  final Color fg;
  final Color muted;

  /// Opaque card color.
  final Color surface;

  /// Opaque color for sheets, dialogs and anything above a card.
  final Color raised;

  /// Decorative dividers.
  final Color border;

  /// Outline of controls (3:1 against the background).
  final Color edge;

  /// Translucent card fill and its hairline border.
  final Color glass;
  final Color glassBorder;

  /// Fill of the main action. Never use it as text: see [accentText].
  final Color accent;
  final Color onAccent;

  /// The accent as text or icon, readable on [bg], [surface] and [raised].
  final Color accentText;
  final Color error;
  final Color ok;
  final bool isDark;

  /// Very dark shade of the playing song's cover. Only for the player
  /// background.
  final Color accentDeep;

  /// Second color of the song, for the player background.
  final Color glow;

  /// 0..1 mood of the song's cover (calm to energetic). Scales motion speed.
  final double energy;

  static const dark = AppPalette(
    bg: AppColors.ink,
    fg: AppColors.cream,
    muted: AppColors.mutedOnInk,
    surface: AppColors.inkSurface,
    raised: AppColors.inkRaised,
    border: AppColors.inkBorder,
    edge: Color(0xFF8A7096),
    glass: Color(0x8F22132E),
    glassBorder: Color(0x24FBF1E8),
    accentText: AppColors.primary,
    error: Color(0xFFFF8A8F),
    ok: Color(0xFF8FE3B4),
    isDark: true,
  );

  static const light = AppPalette(
    bg: AppColors.paper,
    fg: AppColors.plum,
    muted: AppColors.mutedOnPaper,
    surface: AppColors.paperSurface,
    raised: AppColors.paperRaised,
    border: AppColors.paperBorder,
    edge: Color(0xFF8A7096),
    glass: Color(0xD9FFFFFF),
    glassBorder: Color(0x80D2C1DA),
    accentText: AppColors.primaryOnPaper,
    error: Color(0xFFB3202B),
    ok: Color(0xFF1D6B40),
    isDark: false,
  );

  @override
  AppPalette copyWith({Color? accentDeep, Color? glow, double? energy}) =>
      AppPalette(
        bg: bg,
        fg: fg,
        muted: muted,
        surface: surface,
        raised: raised,
        border: border,
        edge: edge,
        glass: glass,
        glassBorder: glassBorder,
        accentText: accentText,
        error: error,
        ok: ok,
        isDark: isDark,
        accent: accent,
        onAccent: onAccent,
        accentDeep: accentDeep ?? this.accentDeep,
        glow: glow ?? this.glow,
        energy: energy ?? this.energy,
      );

  @override
  AppPalette lerp(AppPalette? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      bg: c(bg, other.bg),
      fg: c(fg, other.fg),
      muted: c(muted, other.muted),
      surface: c(surface, other.surface),
      raised: c(raised, other.raised),
      border: c(border, other.border),
      edge: c(edge, other.edge),
      glass: c(glass, other.glass),
      glassBorder: c(glassBorder, other.glassBorder),
      accentText: c(accentText, other.accentText),
      error: c(error, other.error),
      ok: c(ok, other.ok),
      isDark: t < 0.5 ? isDark : other.isDark,
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      accentDeep: c(accentDeep, other.accentDeep),
      glow: c(glow, other.glow),
      energy: energy + (other.energy - energy) * t,
    );
  }
}

extension PaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}

/// Typography: the Anek family for everything. Each Indian script falls back
/// to its own Anek font; other scripts use the system font. Smallest size 13.
class AppText {
  AppText._();

  static const family = 'Anek';
  static const fallback = ['AnekDevanagari', 'AnekGujarati', 'AnekGurmukhi'];

  /// Titles.
  static TextStyle display(double size, {Color? color}) =>
      ui(size, color: color, weight: FontWeight.w700, height: 1.15);

  /// Everything else. To change the weight later, call this again: the font
  /// is variable, so `copyWith(fontWeight:)` alone has no effect.
  static TextStyle ui(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w400,
    double? letterSpacing,
    double? height,
  }) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontSize: size,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    color: color,
    letterSpacing: letterSpacing,
    height: height ?? 1.35,
  );
}

class AppTheme {
  AppTheme._();

  static final dark = _build(AppPalette.dark);
  static final light = _build(AppPalette.light);

  static final _cache = <(bool, SongColors), ThemeData>{};

  /// Theme for a dark or light screen with the given accent. Cached, since
  /// every screen asks for it on each song change.
  static ThemeData of({
    required bool dark,
    SongColors colors = AccentController.defaults,
  }) {
    if (_cache.length > 24) _cache.clear();
    return _cache.putIfAbsent(
      (dark, colors),
      () => _build(
        (dark ? AppPalette.dark : AppPalette.light).copyWith(
          accentDeep: colors.deep,
          glow: colors.accent,
          energy: colors.energy,
        ),
      ),
    );
  }

  /// Opaque fill of sheets and dialogs.
  static Color sheetColor(AppPalette p) => p.isDark ? p.raised : p.surface;

  static OutlineInputBorder _field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );

  static ThemeData _build(AppPalette p) {
    final brightness = p.isDark ? Brightness.dark : Brightness.light;
    final base = ThemeData(brightness: brightness, useMaterial3: true);
    final text = base.textTheme.apply(
      fontFamily: AppText.family,
      fontFamilyFallback: AppText.fallback,
      bodyColor: p.fg,
      displayColor: p.fg,
    );
    final buttonText = AppText.ui(16, weight: FontWeight.w700);

    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: p.accent,
        onPrimary: p.onAccent,
        secondary: p.fg,
        onSecondary: p.bg,
        error: p.error,
        onError: p.bg,
        surface: p.bg,
        onSurface: p.fg,
        onSurfaceVariant: p.muted,
        surfaceContainerHighest: p.raised,
        outline: p.border,
      ),
      textTheme: text,
      iconTheme: IconThemeData(color: p.fg, size: 22),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      splashFactory: NoSplash.splashFactory,
      // 3D depth transition for every pushed screen, on every platform.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const DepthPageTransitionsBuilder(),
        },
      ),
      highlightColor: p.fg.withValues(alpha: 0.04),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.accentText,
        selectionColor: p.accent.withValues(alpha: 0.35),
        selectionHandleColor: p.accentText,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: sheetColor(p),
        modalBackgroundColor: sheetColor(p),
        modalBarrierColor: const Color(0xB80B0410),
        showDragHandle: true,
        dragHandleColor: p.edge,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: sheetColor(p),
        titleTextStyle: AppText.display(20, color: p.fg),
        contentTextStyle: AppText.ui(15, color: p.muted),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.fg,
        actionTextColor: p.isDark
            ? AppColors.primaryOnPaper
            : AppColors.primary,
        contentTextStyle: AppText.ui(14, color: p.bg),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          disabledBackgroundColor: p.raised,
          disabledForegroundColor: p.muted,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          textStyle: buttonText,
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.fg,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: buttonText,
          side: BorderSide(color: p.edge),
          shape: const StadiumBorder(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentText,
          minimumSize: const Size(48, 48),
          textStyle: AppText.ui(15, weight: FontWeight.w600),
          shape: const StadiumBorder(),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.onAccent : p.edge,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accent : p.raised,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accent : p.edge,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.accent,
        inactiveTrackColor: p.border,
        thumbColor: p.fg,
        overlayColor: p.accent.withValues(alpha: 0.16),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        hintStyle: AppText.ui(15, color: p.muted),
        errorStyle: AppText.ui(13, color: p.error),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: _field(p.edge),
        enabledBorder: _field(p.edge),
        focusedBorder: _field(p.accentText, 2),
        errorBorder: _field(p.error),
        focusedErrorBorder: _field(p.error, 2),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accentText),
      extensions: [p],
    );
  }
}

/// Gives a screen the listener's theme (phone setting, dark or light) and the
/// matching status-bar icons. The playing song only changes the player's
/// background colors, never the accent.
class ThemedScreen extends StatelessWidget {
  const ThemedScreen({super.key, required this.child, this.songColors = false});

  final Widget child;

  /// Follow the playing song's colors. Only the player needs this, and it
  /// rebuilds the whole screen while the colors fade.
  final bool songColors;

  static bool isDark(BuildContext context) =>
      switch (context.watch<ThemeModeController?>()?.mode ??
      AppThemeMode.system) {
        AppThemeMode.dark => true,
        AppThemeMode.light => false,
        AppThemeMode.system =>
          MediaQuery.platformBrightnessOf(context) == Brightness.dark,
      };

  @override
  Widget build(BuildContext context) {
    final colors = songColors
        ? context.select<AccentController, SongColors>((a) => a.colors)
        : AccentController.defaults;
    final dark = isDark(context);

    return AnimatedTheme(
      data: AppTheme.of(dark: dark, colors: colors),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOutCubic,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
              systemNavigationBarContrastEnforced: false,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness: dark
                  ? Brightness.light
                  : Brightness.dark,
            ),
        child: child,
      ),
    );
  }
}
