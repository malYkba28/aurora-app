import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

void main() {
  late ServidorFalso srv;
  late Sesion sesion;
  late List<Map<String, dynamic>> enviados;
  var paso = 'listo';
  var menor = false;

  setUp(() {
    srv = ServidorFalso();
    enviados = [];
    paso = 'listo';
    menor = false;
    final almacen = AlmacenEnMemoria()
      ..datos['access_token'] = 'A'
      ..datos['refresh_token'] = 'R';
    sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
    srv.on('GET /auth/yo', (_) => {...usuario, 'es_menor': menor});
    srv.on('GET /cuenta/estado', (_) => estado(paso));
    srv.on('GET /emergencia/datos-sin-conexion', (_) => {'linea_crisis': linea, 'contactos': [], 'texto_sms': 'x'});
    srv.on('GET /animo/resumen', (_) => {'dias': 7, 'registros': 0, 'promedio': null, 'ultimo': null});
    srv.on('GET /cuenta/uso', (_) => {'mensajes_enviados': 0, 'mensajes_restantes': 20, 'minutos_juego': 0});
    srv.on('GET /avatar', (_) => {'tipo_base': 'animal', 'configuracion': {}});
    srv.on('GET /animo', (_) => []);
    srv.on('GET /chat/conversaciones', (_) => [
          {'id': 2, 'iniciada_en': '2026-12-15T18:00:00'},
          {'id': 1, 'iniciada_en': '2026-12-10T18:00:00'},
        ]);
    srv.on('GET /chat/conversaciones/2/mensajes', (_) => [
          {'id': 21, 'emisor': 'usuario', 'texto': 'Mensaje de hoy', 'creado_en': '2026-12-15T18:00:00'},
          {'id': 22, 'emisor': 'rayito', 'texto': 'Respuesta de hoy', 'creado_en': '2026-12-15T18:00:01'},
        ]);
    srv.on('GET /chat/conversaciones/1/mensajes', (_) => [
          {'id': 11, 'emisor': 'rayito', 'texto': 'Plática vieja', 'creado_en': '2026-12-10T18:00:00'},
        ]);
  });

  Future<void> abrir(WidgetTester t) async {
    t.view.physicalSize = const Size(1200, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await sesion.iniciar();
    await t.pumpWidget(AuroraApp(
      sesion: sesion,
      lanzador: LanzadorFalso(),
      ubicador: const UbicadorFalso(),
      recordatorios: RecordatoriosFalsos(disponible: false),
    ));
    await esperar(t);
  }

  testWidgets('cuenta de 16-17 años: primero pide los datos y el permiso del tutor', (t) async {
    paso = 'datos_tutor';
    menor = true;
    srv.on('PUT /cuenta/tutor', (r) {
      enviados.add(ServidorFalso.cuerpo(r));
      paso = 'listo';
      return {'nombre': 'María López', 'telefono': '3271000000', 'consentimiento_dado': true, 'ine_verificada': false};
    });
    await abrir(t);
    expect(find.text('Tu madre, padre o tutor'), findsOneWidget);
    await t.enterText(find.byKey(const Key('tutor_nombre')), 'María López');
    await t.enterText(find.byKey(const Key('tutor_telefono')), '12');
    await t.tap(find.byKey(const Key('tutor_guardar'))); // sin permiso marcado no hace nada
    await esperar(t);
    expect(enviados, isEmpty);
    await t.tap(find.byKey(const Key('tutor_permiso')));
    await t.pump();
    await t.tap(find.byKey(const Key('tutor_guardar')));
    await t.pump();
    expect(find.text('Teléfono inválido (10 dígitos)'), findsOneWidget);
    await t.enterText(find.byKey(const Key('tutor_telefono')), '3271000000');
    await t.tap(find.byKey(const Key('tutor_guardar')));
    await esperar(t);
    expect(enviados, [
      {'nombre': 'María López', 'telefono': '3271000000', 'consentimiento': true}
    ]);
    expect(find.text('Inicio'), findsOneWidget);
    // en Perfil aparece "Mi tutor" para corregir los datos
    await t.tap(find.text('Perfil'));
    await esperar(t);
    expect(find.text('Mi tutor'), findsOneWidget);
  });

  testWidgets('un adulto no ve "Mi tutor" en Perfil', (t) async {
    await abrir(t);
    await t.tap(find.text('Perfil'));
    await esperar(t);
    expect(find.text('Mi tutor'), findsNothing);
  });

  testWidgets('chat: se puede abrir una conversación anterior', (t) async {
    await abrir(t);
    await t.tap(find.text('Chat'));
    await esperar(t);
    expect(find.text('Mensaje de hoy'), findsOneWidget);
    await t.tap(find.byTooltip('Más opciones'));
    await esperar(t);
    await t.tap(find.text('Conversaciones anteriores'));
    await esperar(t);
    await t.tap(find.text('Conversación del jue 10 dic'));
    await esperar(t);
    expect(find.text('Plática vieja'), findsOneWidget);
    expect(find.text('Mensaje de hoy'), findsNothing);
  });

  testWidgets('chat: reportar una respuesta de Rayito', (t) async {
    srv.on('POST /chat/mensajes/22/reporte', (r) {
      enviados.add(ServidorFalso.cuerpo(r));
      return {'id': 1, 'mensaje': 'Gracias. Revisaremos esta respuesta.'};
    });
    await abrir(t);
    await t.tap(find.text('Chat'));
    await esperar(t);
    // solo las respuestas de Rayito se pueden reportar
    expect(find.bySemanticsLabel('Reportar respuesta'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Reportar respuesta'));
    await esperar(t);
    await t.tap(find.text('Dijo algo incorrecto'));
    await esperar(t);
    expect(enviados, [
      {'motivo': 'incorrecta'}
    ]);
    expect(find.text('Gracias. Revisaremos esta respuesta.'), findsOneWidget);
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
