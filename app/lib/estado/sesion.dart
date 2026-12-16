import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../api/api.dart';

enum EstadoSesion { cargando, sinSesion, conSesion }

/// Estado global: si hay sesión, quién es el usuario y qué paso del registro le falta.
class Sesion extends ChangeNotifier {
  Sesion(this.api) {
    api.alPerderSesion = _perdida;
  }

  final Api api;

  EstadoSesion estado = EstadoSesion.cargando;
  Map<String, dynamic>? usuario;
  Map<String, dynamic>? cuenta; // respuesta de /cuenta/estado

  String get siguientePaso => (cuenta?['siguiente_paso'] as String?) ?? 'listo';
  String get nombreCorto {
    final n = (usuario?['nombre'] as String?) ?? '';
    return n.split(' ').first;
  }

  static const kDatosEmergencia = 'datos_emergencia';

  /// Al abrir la app: si hay tokens guardados, intenta recuperar la sesión.
  Future<void> iniciar() async {
    if (!await api.tieneSesion()) {
      _cambiar(EstadoSesion.sinSesion);
      return;
    }
    try {
      await refrescar();
      _cambiar(EstadoSesion.conSesion);
    } on ApiError catch (e) {
      if (e.status == 401) {
        await api.borrarTokens();
        _cambiar(EstadoSesion.sinSesion);
      } else {
        // Sin conexión: se queda en la bienvenida pero conserva los tokens para reintentar
        _cambiar(EstadoSesion.sinSesion);
      }
    }
  }

  /// Vuelve a pedir los datos del usuario y el estado de la cuenta.
  Future<void> refrescar() async {
    usuario = await api.get('/auth/yo') as Map<String, dynamic>;
    cuenta = await api.get('/cuenta/estado') as Map<String, dynamic>;
    notifyListeners();
    guardarDatosEmergencia(); // sin await: no debe frenar la app
  }

  Future<void> login(String usuarioTexto, String contrasena) async {
    final t = await api.publico('POST', '/auth/login', {
      'usuario': usuarioTexto.trim(),
      'contrasena': contrasena,
      'dispositivo': kIsWeb ? 'web' : defaultTargetPlatform.name,
    });
    await api.guardarTokens(t as Map<String, dynamic>);
    await refrescar();
    _cambiar(EstadoSesion.conSesion);
  }

  Future<void> registrar({
    required String nombre,
    String? correo,
    String? telefono,
    required String contrasena,
    required DateTime nacimiento,
  }) async {
    final fecha = '${nacimiento.year.toString().padLeft(4, '0')}-'
        '${nacimiento.month.toString().padLeft(2, '0')}-${nacimiento.day.toString().padLeft(2, '0')}';
    await api.publico('POST', '/auth/registro', {
      'nombre': nombre.trim(),
      if (correo != null && correo.trim().isNotEmpty) 'correo': correo.trim(),
      if (telefono != null && telefono.trim().isNotEmpty) 'telefono': telefono.trim(),
      'contrasena': contrasena,
      'fecha_nacimiento': fecha,
    });
    await login((correo != null && correo.trim().isNotEmpty) ? correo : telefono!, contrasena);
  }

  Future<void> cerrarSesion() async {
    final refresh = await api.refreshToken();
    if (refresh != null) {
      try {
        await api.publico('POST', '/auth/logout', {'refresh_token': refresh});
      } catch (_) {
        // aunque falle, se cierra la sesión en el celular
      }
    }
    await _limpiar();
  }

  Future<void> borrarCuenta(String contrasena) async {
    await api.delete('/cuenta', {'contrasena': contrasena, 'confirmacion': 'BORRAR'});
    await _limpiar();
  }

  /// RF35: guarda en el celular la línea de crisis y los contactos para usar el botón sin internet.
  Future<void> guardarDatosEmergencia() async {
    try {
      final d = await api.get('/emergencia/datos-sin-conexion');
      await api.almacen.escribir(kDatosEmergencia, jsonEncode(d));
    } catch (_) {
      // se intenta de nuevo la próxima vez
    }
  }

  Future<Map<String, dynamic>?> datosEmergenciaGuardados() async {
    final t = await api.almacen.leer(kDatosEmergencia);
    return t == null ? null : jsonDecode(t) as Map<String, dynamic>;
  }

  Future<void> _limpiar() async {
    await api.borrarTokens();
    await api.almacen.borrar(kDatosEmergencia);
    usuario = null;
    cuenta = null;
    _cambiar(EstadoSesion.sinSesion);
  }

  void _perdida() {
    usuario = null;
    cuenta = null;
    _cambiar(EstadoSesion.sinSesion);
  }

  void _cambiar(EstadoSesion e) {
    estado = e;
    notifyListeners();
  }
}
