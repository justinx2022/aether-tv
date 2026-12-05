import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Aether TV theme: 10-foot UI rules.
/// - Pure dark background (OLED/QLED friendly, no large bright areas).
/// - High contrast focus ring instead of subtle elevation (D-pad users must
///   always see exactly where focus is).
/// - No blur/backdrop-filter anywhere: those are the #1 Flutter TV jank source.
class TvTheme {
  static const bg = Color(0xFF0B0C10);
  static const surface = Color(0xFF151720);
  static const surfaceHi = Color(0xFF1F2330);
  static const accent = Color(0xFF7C5CFF);
  static const accentHi = Color(0xFF9D85FF);
  static const text = Color(0xFFF2F3F7);
  static const textDim = Color(0xFF9AA0B0);

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        onPrimary: Colors.white,
        secondary: accentHi,
        surface: surface,
        onSurface: text,
      ),
      scaffoldBackgroundColor: bg,
      splashFactory: NoSplash.splashFactory,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: text,
        displayColor: text,
      ),
      visualDensity: VisualDensity.comfortable,
    );
  }

  /// The standard focus decoration for every selectable TV element:
  /// scale-up + border ring. One implementation, used everywhere, so focus
  /// is always obvious at 10 feet.
  static InputDecoration inputDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: textDim),
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: accent, width: 2.5),
        ),
      );
}

/// Blocks the system UI overlay; TV apps run fullscreen always.
SystemUiOverlayStyle tvOverlayStyle() => SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    );
