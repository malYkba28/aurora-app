import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef Ruta = Object? Function(http.Request r);

/// Backend falso para las pruebas: responde según "MÉTODO /ruta".
class ServidorFalso {
  final Map<String, Ruta> rutas = {};
  final List<String> llamadas = [];
  bool sinConexion = false;

  void on(String clave, Ruta f) => rutas[clave] = f;

  late final MockClient cliente = MockClient((r) async {
    final clave = '${r.method} ${r.url.path}';
    llamadas.add(clave);
    if (sinConexion) throw http.ClientException('sin red');
    final f = rutas[clave];
    if (f == null) return http.Response(jsonEncode({'detail': 'No existe $clave'}), 404);
    final res = f(r);
    if (res is http.Response) return res;
    return http.Response.bytes(utf8.encode(jsonEncode(res)), 200,
        headers: {'content-type': 'application/json'});
  });

  static Map<String, dynamic> cuerpo(http.Request r) => jsonDecode(r.body) as Map<String, dynamic>;

  static http.Response vacio() => http.Response('', 204);

  static http.Response error(int status, String detalle) =>
      http.Response.bytes(utf8.encode(jsonEncode({'detail': detalle})), status);
}
