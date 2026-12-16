import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'almacen_tokens.dart';

/// Error de la API con un mensaje listo para mostrar al usuario.
class ApiError implements Exception {
  ApiError(this.status, this.mensaje);
  final int status;
  final String mensaje;

  bool get sinConexion => status == 0;

  @override
  String toString() => 'ApiError($status): $mensaje';
}

/// Cliente del backend de Aurora. Renueva la sesión sola cuando el token de acceso vence.
class Api {
  Api({required this.baseUrl, required this.almacen, http.Client? cliente})
      : _http = cliente ?? http.Client();

  final String baseUrl;
  final AlmacenTokens almacen;
  final http.Client _http;

  static const _kAccess = 'access_token';
  static const _kRefresh = 'refresh_token';
  static const _timeout = Duration(seconds: 30);

  /// Se llama cuando la sesión ya no se puede renovar (la app vuelve a la bienvenida).
  void Function()? alPerderSesion;

  Future<bool> tieneSesion() async => (await almacen.leer(_kRefresh)) != null;

  Future<void> guardarTokens(Map<String, dynamic> t) async {
    await almacen.escribir(_kAccess, t['access_token'] as String);
    await almacen.escribir(_kRefresh, t['refresh_token'] as String);
  }

  Future<void> borrarTokens() async {
    await almacen.borrar(_kAccess);
    await almacen.borrar(_kRefresh);
  }

  Future<String?> refreshToken() => almacen.leer(_kRefresh);

  // ---------- métodos públicos ----------

  Future<dynamic> get(String ruta) => _enviar('GET', ruta);
  Future<dynamic> post(String ruta, [Object? cuerpo]) => _enviar('POST', ruta, cuerpo);
  Future<dynamic> put(String ruta, Object cuerpo) => _enviar('PUT', ruta, cuerpo);
  Future<dynamic> delete(String ruta, [Object? cuerpo]) => _enviar('DELETE', ruta, cuerpo);

  /// Petición sin token (registro, login).
  Future<dynamic> publico(String metodo, String ruta, Object cuerpo) =>
      _enviar(metodo, ruta, cuerpo, false);

  // ---------- internos ----------

  Future<dynamic> _enviar(String metodo, String ruta, [Object? cuerpo, bool conToken = true]) async {
    var r = await _crudo(metodo, ruta, cuerpo, conToken);
    if (r.statusCode == 401 && conToken) {
      final renovado = await _renovar();
      if (renovado == null) {
        // sin conexión al renovar: no se cierra la sesión
        throw ApiError(0, 'No hay conexión con el servidor. Revisa tu internet.');
      } else if (renovado) {
        r = await _crudo(metodo, ruta, cuerpo, conToken);
      } else {
        await borrarTokens();
        alPerderSesion?.call();
      }
    }
    return _procesar(r);
  }

  Future<http.Response> _crudo(String metodo, String ruta, Object? cuerpo, bool conToken) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (conToken) {
      final t = await almacen.leer(_kAccess);
      if (t != null) headers['Authorization'] = 'Bearer $t';
    }
    final req = http.Request(metodo, Uri.parse('$baseUrl$ruta'))..headers.addAll(headers);
    if (cuerpo != null) req.body = jsonEncode(cuerpo);
    try {
      final enviado = await _http.send(req).timeout(_timeout);
      return await http.Response.fromStream(enviado);
    } on TimeoutException {
      throw ApiError(0, 'El servidor tardó demasiado en responder. Revisa tu conexión.');
    } on ApiError {
      rethrow;
    } catch (_) {
      throw ApiError(0, 'No hay conexión con el servidor. Revisa tu internet.');
    }
  }

  Completer<bool?>? _renovando;

  /// Cambia el refresh token por uno nuevo. Si varias peticiones fallan a la vez, solo renueva una vez.
  /// Devuelve true si renovó, false si el refresh ya no sirve y null si no hubo conexión.
  Future<bool?> _renovar() async {
    if (_renovando != null) return _renovando!.future;
    final c = _renovando = Completer<bool?>();
    try {
      final refresh = await almacen.leer(_kRefresh);
      if (refresh == null) {
        c.complete(false);
      } else {
        final r = await _crudo('POST', '/auth/refresh', {'refresh_token': refresh}, false);
        if (r.statusCode == 200) {
          await guardarTokens(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>);
          c.complete(true);
        } else {
          c.complete(false);
        }
      }
    } on ApiError {
      c.complete(null);
    } catch (_) {
      c.complete(false);
    } finally {
      _renovando = null;
    }
    return c.future;
  }

  dynamic _procesar(http.Response r) {
    final texto = utf8.decode(r.bodyBytes);
    final datos = texto.isEmpty ? null : _jsonSeguro(texto);
    if (r.statusCode >= 200 && r.statusCode < 300) return datos;
    throw ApiError(r.statusCode, _mensaje(r.statusCode, datos));
  }

  static dynamic _jsonSeguro(String texto) {
    try {
      return jsonDecode(texto);
    } catch (_) {
      return texto;
    }
  }

  static String _mensaje(int status, dynamic datos) {
    if (datos is Map && datos['detail'] is String) return datos['detail'] as String;
    if (datos is Map && datos['detail'] is List && (datos['detail'] as List).isNotEmpty) {
      // Errores de validación de FastAPI
      final primero = (datos['detail'] as List).first;
      final msg = primero is Map ? '${primero['msg']}' : '$primero';
      return msg.replaceFirst('Value error, ', '');
    }
    if (status >= 500) return 'Hubo un problema en el servidor. Intenta de nuevo.';
    return 'No se pudo completar la acción ($status).';
  }
}
