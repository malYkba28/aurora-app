import 'package:geolocator/geolocator.dart';

/// Punto en el mapa que se manda con la alerta (RF14) y en el SMS sin internet (RF35).
class Ubicacion {
  const Ubicacion(this.latitud, this.longitud, [this.precisionMetros]);
  final double latitud;
  final double longitud;
  final double? precisionMetros;

  Map<String, dynamic> toJson() => {
        'latitud': latitud,
        'longitud': longitud,
        if (precisionMetros != null) 'precision_metros': precisionMetros,
      };

  String get enlaceMapa => 'https://maps.google.com/?q=${latitud.toStringAsFixed(6)},${longitud.toStringAsFixed(6)}';
}

/// Obtiene la ubicación del celular. Nunca lanza errores: si no hay permiso, GPS o tiempo, devuelve null
/// (la emergencia sigue sin ubicación). Se puede reemplazar en las pruebas.
class Ubicador {
  const Ubicador();

  Future<Ubicacion?> obtener({Duration limite = const Duration(seconds: 8)}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) permiso = await Geolocator.requestPermission();
      if (permiso == LocationPermission.denied || permiso == LocationPermission.deniedForever) return null;
      final p = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(accuracy: LocationAccuracy.high, timeLimit: limite),
      );
      return Ubicacion(p.latitude, p.longitude, p.accuracy);
    } catch (_) {
      try {
        final p = await Geolocator.getLastKnownPosition(); // no existe en web: cae al catch
        return p == null ? null : Ubicacion(p.latitude, p.longitude, p.accuracy);
      } catch (_) {
        return null;
      }
    }
  }
}
