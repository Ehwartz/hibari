// Colours, type and the presets for the table cloth and the page background
// (the same values as the web frontend: index.css, lib/appearance.ts).
import 'dart:io';

import 'package:material_ui/material_ui.dart';

class C {
  static const emerald = Color(0xFF34D399);
  static const emerald300 = Color(0xFF6EE7B7);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const amber = Color(0xFFFBBF24);
  static const rose = Color(0xFFFDA4AF);
  static const rose600 = Color(0xFFE11D48);
  static const sky = Color(0xFFBAE6FD);
  static const white = Color(0xFFFFFFFF);
  static Color w(double a) => Color.fromRGBO(255, 255, 255, a);
  static Color b(double a) => Color.fromRGBO(0, 0, 0, a);
}

/// Table cloth presets: [centre, edge] of the radial gradient.
const felts = <String, (String, Color, Color)>{
  'green': ('经典绿', Color(0xFF2A6B4F), Color(0xFF143A2B)),
  'blue': ('深海蓝', Color(0xFF285A8A), Color(0xFF112A46)),
  'red': ('酒红', Color(0xFF7A2D33), Color(0xFF3A1317)),
  'purple': ('暮紫', Color(0xFF5A3B7A), Color(0xFF281A3B)),
  'brown': ('木色', Color(0xFF7A5A36), Color(0xFF38270F)),
  'gray': ('石墨', Color(0xFF4A5560), Color(0xFF1D2329)),
};

/// Page background presets.
const backgrounds = <String, (String, Color)>{
  'dark': ('墨绿', Color(0xFF0B1310)),
  'navy': ('夜蓝', Color(0xFF0A1120)),
  'wine': ('暗红', Color(0xFF190C11)),
  'charcoal': ('炭黑', Color(0xFF121212)),
  'slate': ('石板', Color(0xFF17212B)),
};

final String uiFont = Platform.isMacOS ? 'PingFang SC' : (Platform.isWindows ? 'Microsoft YaHei UI' : 'Noto Sans CJK SC');
const uiFontFallback = ['Microsoft YaHei', 'PingFang SC', 'Noto Sans CJK SC', 'Noto Sans SC', 'sans-serif'];

/// Tabular figures, for numbers in columns and counters.
const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: uiFont,
    fontFamilyFallback: uiFontFallback,
    colorScheme: const ColorScheme.dark(
      primary: C.emerald,
      onPrimary: Color(0xFF04120C),
      secondary: C.amber,
      surface: Color(0xFF101A16),
      error: C.rose,
    ),
    scaffoldBackgroundColor: const Color(0xFF0B1310),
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
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: C.emerald)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: C.emerald,
      inactiveTrackColor: C.w(0.12),
      thumbColor: C.emerald,
      overlayShape: SliderComponentShape.noOverlay,
      trackHeight: 4,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: const Color(0xF0131D19), borderRadius: BorderRadius.circular(6), border: Border.all(color: C.w(0.1))),
      textStyle: const TextStyle(fontSize: 12, color: C.white),
      waitDuration: const Duration(milliseconds: 400),
    ),
    scrollbarTheme: ScrollbarThemeData(thumbColor: WidgetStatePropertyAll(C.w(0.18)), thickness: const WidgetStatePropertyAll(6)),
  );
}
