import 'package:material_ui/material_ui.dart';

/// Colores de la identidad visual de Aurora (documento de requisitos).
class ColoresAurora {
  static const durazno = Color(0xFFF6A97A); // principal
  static const lavanda = Color(0xFFB8A9E0); // secundario
  static const sol = Color(0xFFFFD36E); // acento
  static const crema = Color(0xFFFFF8F0); // fondo
  static const noche = Color(0xFF2E3352); // texto
  static const emergencia = Color(0xFFE5484D); // SOLO para el botón de emergencia
}

/// Con [altoContraste] el texto es casi negro, el color principal más oscuro y las tarjetas
/// y campos llevan borde marcado (RNF08).
ThemeData temaAurora({bool altoContraste = false}) {
  final texto = altoContraste ? const Color(0xFF12142A) : ColoresAurora.noche;
  final esquema = ColorScheme.fromSeed(
    seedColor: ColoresAurora.durazno,
    primary: altoContraste ? const Color(0xFF8A3A12) : const Color(0xFFC8693A),
    secondary: ColoresAurora.lavanda,
    tertiary: ColoresAurora.sol,
    surface: ColoresAurora.crema,
    onSurface: texto,
    onSurfaceVariant: altoContraste ? texto : null,
    outline: altoContraste ? texto : null,
    error: const Color(0xFFB3261E),
  );
  final borde = altoContraste ? BorderSide(color: texto, width: 1.5) : BorderSide.none;
  final redondo = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return ThemeData(
    colorScheme: esquema,
    scaffoldBackgroundColor: ColoresAurora.crema,
    appBarTheme: AppBarTheme(
      backgroundColor: ColoresAurora.crema,
      foregroundColor: texto,
      elevation: 0,
      centerTitle: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: redondo,
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: redondo, minimumSize: const Size.fromHeight(52)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: altoContraste
          ? OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: borde)
          : null,
    ),
    cardTheme: CardThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: borde),
      elevation: 0,
      color: Colors.white,
    ),
  );
}
