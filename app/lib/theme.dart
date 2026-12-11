import 'package:material_ui/material_ui.dart';

/// Visual do app: cores, cartões e números.
/// Cada pessoa tem uma cor fixa (pela ordem de cadastro), igual nos dois celulares.

const brand = Color(0xFF1E6B5C);

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

class Palette {
  /// Cor de cada pessoa: verde e vinho.
  static const _people = [Color(0xFF23806C), Color(0xFFB0507A), Color(0xFF3D6FB0)];
  static const _peopleDark = [Color(0xFF4FC2A6), Color(0xFFE58AAE), Color(0xFF7FA8E0)];

  /// Degradês do cartão de destaque.
  static const _heroes = [
    [Color(0xFF123F37), Color(0xFF237A67)],
    [Color(0xFF55213A), Color(0xFFA0476E)],
    [Color(0xFF1C3354), Color(0xFF3D6FB0)],
  ];
  static const couple = [Color(0xFF14363F), Color(0xFF1F6B5C), Color(0xFF6E3A57)];

  static Color person(BuildContext c, int i) => (isDark(c) ? _peopleDark : _people)[i % _people.length];
  static List<Color> hero(int i) => _heroes[i % _heroes.length];

  static Color gain(BuildContext c) => isDark(c) ? const Color(0xFF5FD39A) : const Color(0xFF1C8A57);
  static Color loss(BuildContext c) => isDark(c) ? const Color(0xFFFF8A80) : const Color(0xFFC62828);
  static Color gold(BuildContext c) => isDark(c) ? const Color(0xFFF2B95A) : const Color(0xFFC98712);
  static Color warn(BuildContext c) => isDark(c) ? const Color(0xFFF2B95A) : const Color(0xFFB26A00);
  static Color card(BuildContext c) => isDark(c) ? const Color(0xFF17201D) : Colors.white;
  static Color soft(BuildContext c) => isDark(c) ? const Color(0xFF1F2A26) : const Color(0xFFF1F3EE);
  static Color muted(BuildContext c) => Theme.of(c).colorScheme.onSurfaceVariant;

  /// Gráfico "Tudo junto": o fundo e os outros investimentos (par conferido para daltonismo, no claro e no escuro).
  static Color fundLayer(BuildContext c) => isDark(c) ? const Color(0xFF2A9F82) : const Color(0xFF007A5E);
  static Color othersLayer(BuildContext c) => isDark(c) ? const Color(0xFFCC912A) : const Color(0xFFC98712);
}

/// Números com todos os dígitos da mesma largura (valores não "dançam").
const tabular = [FontFeature.tabularFigures()];

TextStyle numStyle(TextStyle? base, {FontWeight weight = FontWeight.w700, Color? color}) =>
    (base ?? const TextStyle()).copyWith(fontWeight: weight, color: color, fontFeatures: tabular, letterSpacing: -0.3);

/// "ana" -> "Ana"
String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// [seed]: cor da bandeira do destino perto da viagem ("clima de viagem"); sem ela, o verde do app.
ThemeData buildTheme(Brightness b, {Color? seed}) {
  final dark = b == Brightness.dark;
  final base = ColorScheme.fromSeed(seedColor: seed ?? brand, brightness: b);
  final bg = dark ? const Color(0xFF0D1311) : const Color(0xFFF3F4EF);
  final card = dark ? const Color(0xFF17201D) : Colors.white;
  final soft = dark ? const Color(0xFF1F2A26) : const Color(0xFFF1F3EE);
  final cs = base.copyWith(surface: bg, surfaceContainerLow: card);
  final text = ThemeData(brightness: b, useMaterial3: true).textTheme;

  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c, width: w));

  return ThemeData(
    colorScheme: cs,
    useMaterial3: true,
    scaffoldBackgroundColor: bg,
    textTheme: text.copyWith(
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: card,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: cs.onSurface),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      indicatorColor: cs.primaryContainer,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelMedium?.copyWith(fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: card, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 52), shape: const StadiumBorder(), textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48), shape: const StadiumBorder(), side: BorderSide(color: cs.outlineVariant)),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: const StadiumBorder())),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: seed == null ? (dark ? const Color(0xFF2E9A82) : brand) : (dark ? cs.primaryContainer : cs.primary),
      foregroundColor: seed == null ? Colors.white : (dark ? cs.onPrimaryContainer : cs.onPrimary),
      elevation: 2,
      shape: const StadiumBorder(),
      extendedTextStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: soft,
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(cs.primary, 2),
      errorBorder: border(cs.error),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(style: SegmentedButton.styleFrom(minimumSize: const Size(0, 48))),
    chipTheme: ChipThemeData(shape: const StadiumBorder(), side: BorderSide(color: cs.outlineVariant)),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    dividerTheme: DividerThemeData(color: cs.outlineVariant.withValues(alpha: 0.5), space: 1),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.zero),
    sliderTheme: const SliderThemeData(trackHeight: 6),
  );
}
