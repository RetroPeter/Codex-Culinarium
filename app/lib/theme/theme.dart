import 'package:flutter/material.dart';

/// Farben von Codex Culinarium: Marineblau, Pergament, Koralle.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.card,
    required this.soft,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.accentText,
    required this.button,
    required this.onButton,
    required this.photo,
    required this.ok,
  });

  /// Seitenhintergrund
  final Color bg;

  /// Karten, Listen, Leisten
  final Color card;

  /// Gedämpfte Flächen: Umschalter, Chips, Mengenkästchen
  final Color soft;

  /// Text und Linien-Symbole
  final Color ink;
  final Color muted;
  final Color line;

  /// Koralle: Kochen-Knopf, Markierungen, Hinzufügen
  final Color accent;

  /// Koralle als Schrift (Mengen, Kategorien), dunkel genug zum Lesen
  final Color accentText;

  /// Hauptknöpfe (Weiter, Schritt für Schritt)
  final Color button;
  final Color onButton;

  /// Platzhalter ohne Foto
  final Color photo;

  /// Gedämpftes Grün: Server verbunden und abgeglichen
  final Color ok;

  static const navy = Color(0xFF16324F);
  static const parchment = Color(0xFFF1EBDD);
  static const coral = Color(0xFFE07A5F);

  static const light = Palette(
    bg: Color(0xFFF8F4EA),
    card: Color(0xFFFFFDF8),
    soft: parchment,
    ink: navy,
    muted: Color(0xFF4E5D70),
    line: Color(0xFFE2D9C6),
    accent: coral,
    accentText: Color(0xFFB4513A),
    button: navy,
    onButton: parchment,
    photo: Color(0xFFE9DFCB),
    ok: Color(0xFF2E7D4F),
  );

  static const dark = Palette(
    bg: Color(0xFF0F1A28),
    card: Color(0xFF16263A),
    soft: Color(0xFF1F3149),
    ink: parchment,
    muted: Color(0xFFA9B6C6),
    line: Color(0xFF2A3D56),
    accent: coral,
    accentText: Color(0xFFF2967D),
    button: parchment,
    onButton: navy,
    photo: Color(0xFF22354D),
    ok: Color(0xFF7CC79A),
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color m(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      bg: m(bg, other.bg),
      card: m(card, other.card),
      soft: m(soft, other.soft),
      ink: m(ink, other.ink),
      muted: m(muted, other.muted),
      line: m(line, other.line),
      accent: m(accent, other.accent),
      accentText: m(accentText, other.accentText),
      button: m(button, other.button),
      onButton: m(onButton, other.onButton),
      photo: m(photo, other.photo),
      ok: m(ok, other.ok),
    );
  }
}

extension PaletteX on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;
}

/// Überschriften in Fraunces, sonst Instrument Sans.
const serif = 'Fraunces';
const sans = 'Instrument Sans';

ThemeData buildTheme(Palette p, Brightness b) {
  final scheme = ColorScheme(
    brightness: b,
    primary: p.button,
    onPrimary: p.onButton,
    secondary: p.accent,
    onSecondary: Palette.navy,
    tertiary: p.accentText,
    onTertiary: p.card,
    error: const Color(0xFFC0392B),
    onError: Colors.white,
    surface: p.card,
    onSurface: p.ink,
    surfaceContainerLowest: p.card,
    surfaceContainerLow: p.card,
    surfaceContainer: p.card,
    surfaceContainerHigh: p.card,
    surfaceContainerHighest: p.soft,
    onSurfaceVariant: p.muted,
    outline: p.line,
    outlineVariant: p.line,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: b,
    fontFamily: sans,
    scaffoldBackgroundColor: p.bg,
    extensions: [p],
  );
  TextStyle s(double size, {FontWeight w = FontWeight.w400, Color? c, String? f, double? h}) =>
      TextStyle(fontSize: size, fontWeight: w, color: c ?? p.ink, fontFamily: f ?? sans, height: h);
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      displaySmall: s(34, w: FontWeight.w600, f: serif, h: 1.1),
      headlineMedium: s(28, w: FontWeight.w600, f: serif, h: 1.15),
      headlineSmall: s(24, w: FontWeight.w600, f: serif, h: 1.2),
      titleLarge: s(20, w: FontWeight.w600, f: serif, h: 1.2),
      titleMedium: s(15, w: FontWeight.w600),
      titleSmall: s(13.5, w: FontWeight.w600),
      bodyLarge: s(15.5, h: 1.45),
      bodyMedium: s(14, h: 1.4),
      bodySmall: s(12, c: p.muted),
      labelLarge: s(14, w: FontWeight.w600),
      labelMedium: s(12, w: FontWeight.w500, c: p.muted),
      labelSmall: s(11, w: FontWeight.w600, c: p.accentText),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: s(20, w: FontWeight.w600, f: serif),
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: p.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.ink, width: 1.5),
      ),
      hintStyle: TextStyle(fontFamily: sans, color: p.muted),
      labelStyle: TextStyle(fontFamily: sans, color: p.muted),
      floatingLabelStyle: TextStyle(fontFamily: sans, color: p.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.button,
        foregroundColor: p.onButton,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontFamily: sans, fontWeight: FontWeight.w600, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        side: BorderSide(color: p.ink),
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontFamily: sans, fontWeight: FontWeight.w500, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accentText,
        textStyle: const TextStyle(fontFamily: sans, fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: Palette.navy,
      elevation: 3,
      shape: const CircleBorder(),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.card,
      selectedColor: p.button,
      labelStyle: TextStyle(fontFamily: sans, fontSize: 12.5, color: p.ink),
      secondaryLabelStyle: TextStyle(fontFamily: sans, fontSize: 12.5, color: p.onButton),
      side: BorderSide(color: p.line),
      shape: const StadiumBorder(),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 6),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.soft,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (st) => TextStyle(
          fontFamily: sans,
          fontSize: 11,
          fontWeight: st.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
          color: st.contains(WidgetState.selected) ? p.ink : p.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (st) => IconThemeData(color: st.contains(WidgetState.selected) ? p.ink : p.muted),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.card,
      indicatorColor: p.soft,
      selectedIconTheme: IconThemeData(color: p.ink),
      unselectedIconTheme: IconThemeData(color: p.muted),
      selectedLabelTextStyle: TextStyle(fontFamily: sans, fontSize: 12, fontWeight: FontWeight.w600, color: p.ink),
      unselectedLabelTextStyle: TextStyle(fontFamily: sans, fontSize: 12, color: p.muted),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.line,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: s(20, w: FontWeight.w600, f: serif),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(fontFamily: sans, color: p.bg),
      behavior: SnackBarBehavior.floating,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? p.onButton : p.muted),
      trackColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? p.button : p.soft),
      trackOutlineColor: WidgetStatePropertyAll(p.line),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (st) => st.contains(WidgetState.selected) ? p.button : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(p.onButton),
      side: BorderSide(color: p.muted, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? p.button : p.soft),
        foregroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? p.onButton : p.muted),
        side: WidgetStatePropertyAll(BorderSide(color: p.line)),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: sans, fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent),
    listTileTheme: ListTileThemeData(
      iconColor: p.ink,
      textColor: p.ink,
      titleTextStyle: TextStyle(fontFamily: sans, fontSize: 15, color: p.ink),
      subtitleTextStyle: TextStyle(fontFamily: sans, fontSize: 12.5, color: p.muted),
    ),
  );
}
