import 'package:flutter/foundation.dart';

/// Dirección del backend.
///
/// Se puede cambiar al correr la app:
///   flutter run --dart-define=API_URL=http://192.168.1.50:8000
///
/// Por defecto:
/// - Web / escritorio: http://127.0.0.1:8000
/// - Emulador de Android: http://10.0.2.2:8000 (así ve el emulador a tu laptop)
String get apiUrl {
  const definida = String.fromEnvironment('API_URL');
  if (definida.isNotEmpty) return definida;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://127.0.0.1:8000';
}

/// Número de emergencias en México, se usa si todavía no está configurada la línea de crisis.
const String telefonoEmergencias = '911';
