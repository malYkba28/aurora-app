import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Dónde se guardan los tokens de sesión y los datos para el botón sin internet.
abstract class AlmacenTokens {
  Future<String?> leer(String clave);
  Future<void> escribir(String clave, String valor);
  Future<void> borrar(String clave);
}

/// Almacenamiento cifrado del sistema (Keychain en iOS, Keystore en Android).
class AlmacenSeguro implements AlmacenTokens {
  final _s = const FlutterSecureStorage();
  @override
  Future<String?> leer(String clave) => _s.read(key: clave);
  @override
  Future<void> escribir(String clave, String valor) => _s.write(key: clave, value: valor);
  @override
  Future<void> borrar(String clave) => _s.delete(key: clave);
}

/// Para las pruebas.
class AlmacenEnMemoria implements AlmacenTokens {
  final Map<String, String> datos = {};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> escribir(String clave, String valor) async => datos[clave] = valor;
  @override
  Future<void> borrar(String clave) async => datos.remove(clave);
}
