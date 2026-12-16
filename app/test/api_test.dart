import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'servidor_falso.dart';

void main() {
  late ServidorFalso srv;
  late AlmacenEnMemoria almacen;
  late Api api;

  setUp(() {
    srv = ServidorFalso();
    almacen = AlmacenEnMemoria();
    api = Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente);
  });

  test('manda el token y lee la respuesta', () async {
    almacen.datos['access_token'] = 'A1';
    srv.on('GET /auth/yo', (r) => {'ok': r.headers['Authorization']});
    expect(await api.get('/auth/yo'), {'ok': 'Bearer A1'});
  });

  test('si el token venció, lo renueva una sola vez aunque haya varias peticiones', () async {
    almacen.datos..['access_token'] = 'viejo'..['refresh_token'] = 'R1';
    var renovaciones = 0;
    srv.on('POST /auth/refresh', (r) {
      renovaciones++;
      return {'access_token': 'nuevo', 'refresh_token': 'R2'};
    });
    srv.on('GET /animo', (r) =>
        r.headers['Authorization'] == 'Bearer nuevo' ? [] : ServidorFalso.error(401, 'Token vencido'));
    final rs = await Future.wait([api.get('/animo'), api.get('/animo'), api.get('/animo')]);
    expect(rs, [[], [], []]);
    expect(renovaciones, 1);
    expect(almacen.datos['refresh_token'], 'R2');
  });

  test('si el refresh ya no sirve, borra la sesión y avisa', () async {
    almacen.datos..['access_token'] = 'viejo'..['refresh_token'] = 'R1';
    var perdida = false;
    api.alPerderSesion = () => perdida = true;
    srv.on('POST /auth/refresh', (r) => ServidorFalso.error(401, 'Sesión inválida'));
    srv.on('GET /animo', (r) => ServidorFalso.error(401, 'Token vencido'));
    await expectLater(api.get('/animo'), throwsA(isA<ApiError>().having((e) => e.status, 'status', 401)));
    expect(perdida, isTrue);
    expect(almacen.datos, isEmpty);
  });

  test('sin internet no cierra la sesión', () async {
    almacen.datos..['access_token'] = 'A'..['refresh_token'] = 'R';
    srv.sinConexion = true;
    await expectLater(api.get('/animo'), throwsA(isA<ApiError>().having((e) => e.sinConexion, 'sin conexión', true)));
    expect(almacen.datos['refresh_token'], 'R');
  });

  test('muestra el mensaje del backend en español', () async {
    srv.on('POST /auth/login', (r) => ServidorFalso.error(401, 'Correo o contraseña incorrectos'));
    await expectLater(
      api.publico('POST', '/auth/login', {'usuario': 'a', 'contrasena': 'b'}),
      throwsA(isA<ApiError>().having((e) => e.mensaje, 'mensaje', 'Correo o contraseña incorrectos')),
    );
  });

  test('los errores de validación (422) se traducen a un mensaje legible', () async {
    srv.rutas['POST /auth/registro'] = (r) => ServidorFalso.error(422, 'Datos inválidos');
    await expectLater(api.publico('POST', '/auth/registro', {}), throwsA(isA<ApiError>()));
  });
}
