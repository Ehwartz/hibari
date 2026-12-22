// Colours, type and the presets for the table cloth and the page background.
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'skin.dart';

/// Colours by role, from the current skin.
class C {
  static Color get emerald => Skin.now.accent; // the accent
  static Color get emerald300 => Skin.now.accentSoft; // accent-coloured text
  static Color get emerald500 => Skin.now.accentMid;
  static Color get emerald600 => Skin.now.accentDeep;
  static Color get onAccent => Skin.now.onAccent;
  static const amber = Color(0xFFFBBF24); // fills: the AI's choice
  static Color get gold => Skin.now.gold; // highlighted text
  static Color get rose => Skin.now.rose;
  static const rose600 = Color(0xFFE11D48);
  static Color get sky => Skin.now.light ? const Color(0xFF1569B3) : const Color(0xFFBAE6FD);
  static Color get white => Skin.now.ink; // text
  static Color get panel => Skin.now.panel;

  /// Ink at `a`: text, hairlines, quiet fills. Dark ink on a light page needs a little more.
  static Color w(double a) => Skin.now.ink.withValues(alpha: Skin.now.light && a >= 0.3 ? math.min(1, a + 0.16) : a);

  /// A panel's tint over the page or the cloth.
  static Color b(double a) => Skin.now.veil.withValues(alpha: a == 0 ? 0 : (Skin.now.light ? 0.45 + 0.5 * a : math.min(1, a + 0.08)));
  static Color shadow(double a) => Skin.now.light ? const Color(0xFF274868).withValues(alpha: a * 0.45) : Color.fromRGBO(0, 0, 0, a);
}

/// Table cloth presets besides the theme's own: [centre, edge] of the radial gradient.
const felts = <String, (String, Color, Color)>{
  'green': ('经典绿', Color(0xFF2A6B4F), Color(0xFF143A2B)),
  'blue': ('深海蓝', Color(0xFF285A8A), Color(0xFF112A46)),
  'red': ('酒红', Color(0xFF7A2D33), Color(0xFF3A1317)),
  'purple': ('暮紫', Color(0xFF5A3B7A), Color(0xFF281A3B)),
  'brown': ('木色', Color(0xFF7A5A36), Color(0xFF38270F)),
  'gray': ('石墨', Color(0xFF4A5560), Color(0xFF1D2329)),
};

/// Page background presets besides the theme's own (see backgroundColor).
const backgrounds = <String, (String, Color)>{
  'dark': ('墨绿', Color(0xFF0B1310)),
  'navy': ('夜蓝', Color(0xFF0A1120)),
  'wine': ('暗红', Color(0xFF190C11)),
  'charcoal': ('炭黑', Color(0xFF121212)),
  'slate': ('石板', Color(0xFF17212B)),
};

/// A background preset as shown: a light theme takes a pale tint of it, its text being dark.
Color backgroundColor(String key) {
  final c = (backgrounds[key] ?? backgrounds['dark']!).$2;
  if (!Skin.now.light) return c;
  final h = HSLColor.fromColor(c);
  return h.withLightness(0.88).withSaturation(math.min(h.saturation, 0.35)).toColor();
}

final String uiFont = Platform.isMacOS ? 'PingFang SC' : (Platform.isWindows ? 'Microsoft YaHei UI' : 'Noto Sans CJK SC');
const uiFontFallback = ['Microsoft YaHei', 'PingFang SC', 'Noto Sans CJK SC', 'Noto Sans SC', 'sans-serif'];

/// Tabular figures, for numbers in columns and counters.
const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Skin.now.light ? Brightness.light : Brightness.dark,
    useMaterial3: true,
    fontFamily: uiFont,
    fontFamilyFallback: uiFontFallback,
    colorScheme: (Skin.now.light ? const ColorScheme.light() : const ColorScheme.dark()).copyWith(
      primary: C.emerald,
      onPrimary: C.onAccent,
      secondary: C.amber,
      surface: C.panel,
      onSurface: C.white,
      error: C.rose,
    ),
    scaffoldBackgroundColor: Skin.now.page.last,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: C.w(0.06),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.white, displayColor: C.white),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: C.w(0.08),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: C.w(0.1))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: C.w(0.1))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: C.emerald)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: C.emerald,
      inactiveTrackColor: C.w(0.12),
      thumbColor: C.emerald,
      overlayShape: SliderComponentShape.noOverlay,
      trackHeight: 4,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: C.panel.withValues(alpha: 0.96), borderRadius: BorderRadius.circular(6), border: Border.all(color: C.w(0.1))),
      textStyle: TextStyle(fontSize: 12, color: C.white),
      waitDuration: const Duration(milliseconds: 400),
    ),
    scrollbarTheme: ScrollbarThemeData(thumbColor: WidgetStatePropertyAll(C.w(0.18)), thickness: const WidgetStatePropertyAll(6)),
  );
}
