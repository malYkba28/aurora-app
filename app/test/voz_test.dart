import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:aurora/servicios/voz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

void main() {
  late ServidorFalso srv;
  late Sesion sesion;
  late VozFalsa voz;
  late List<Object?> enviados;
  var acciones = <String, dynamic>{};

  setUp(() {
    srv = ServidorFalso();
    enviados = [];
    acciones = {};
    voz = VozFalsa();
    final almacen = AlmacenEnMemoria()
      ..datos['access_token'] = 'A'
      ..datos['refresh_token'] = 'R';
    sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
    srv.on('GET /auth/yo', (_) => usuario);
    srv.on('GET /cuenta/estado', (_) => estado('listo'));
    srv.on('GET /notificaciones', (_) => {'sin_leer': 0, 'notificaciones': []});
    srv.on('GET /chat/conversaciones', (_) => []);
    srv.on('GET /cuenta/uso', (_) => {'mensajes_enviados': 0, 'mensajes_restantes': 20, 'minutos_juego': 0});
    srv.on('POST /chat/conversaciones', (_) => {'id': 3, 'iniciada_en': '2026-12-23T18:00:00'});
    srv.on('POST /chat/conversaciones/3/mensajes', (r) {
      enviados.add(ServidorFalso.cuerpo(r));
      return {
        'mensaje_usuario': {'id': 50, 'emisor': 'usuario', 'texto': 'x', 'creado_en': '2026-12-23T18:00:00'},
        'respuesta': {
          'id': 51,
          'emisor': 'rayito',
          'texto': '¡Hola! *Aquí* estoy 😊',
          'creado_en': '2026-12-23T18:00:01',
        },
        'nivel_riesgo': 'sin_riesgo',
        'tipo_riesgo': 'ninguno',
        'acciones': acciones,
        'mensajes_restantes_hoy': 19,
      };
    });
  });

  Future<void> abrirChat(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await sesion.iniciar();
    await t.pumpWidget(
      AuroraApp(
        sesion: sesion,
        lanzador: LanzadorFalso(),
        ubicador: const UbicadorFalso(),
        recordatorios: RecordatoriosFalsos(disponible: false),
        voz: voz,
      ),
    );
    await esperar(t);
    await t.tap(find.text('Chat'));
    await esperar(t);
  }

  Future<void> mandar(WidgetTester t, String texto) async {
    await t.enterText(find.byKey(const Key('chat_entrada')), texto);
    await t.tap(find.byKey(const Key('chat_enviar')));
    await esperar(t);
  }

  test('texto para voz quita formato, ligas y emojis', () {
    expect(textoParaVoz('¡Hola! *Aquí* estoy 😊 mira https://x.mx ya'), '¡Hola! Aquí estoy mira ya');
  });

  testWidgets('por defecto Rayito solo escribe; se puede escuchar una respuesta', (t) async {
    await abrirChat(t);
    expect(find.byTooltip('Rayito solo escribe'), findsOneWidget);
    await mandar(t, 'Hola');
    expect(voz.dicho, isEmpty);
    await t.tap(find.bySemanticsLabel('Escuchar respuesta'));
    await esperar(t);
    expect(voz.dicho, [('¡Hola! *Aquí* estoy 😊', false)]);
  });

  testWidgets('con voz activada lee la respuesta, y más tranquilo si hay riesgo (RF52)', (t) async {
    await abrirChat(t);
    await t.tap(find.byKey(const Key('chat_voz')));
    await esperar(t);
    expect(voz.leer, isTrue);
    expect(find.byTooltip('Rayito habla en voz alta'), findsOneWidget);
    await mandar(t, 'Hola');
    expect(voz.dicho.single.$2, isFalse);
    acciones = {'sugerir_cita': true};
    await mandar(t, 'Me siento triste');
    expect(voz.dicho.last.$2, isTrue);
    await t.tap(find.byKey(const Key('chat_voz')));
    await esperar(t);
    expect(voz.leer, isFalse);
    expect(voz.calladas, greaterThan(0));
  });

  testWidgets('dictar por voz escribe en el campo y se puede enviar', (t) async {
    await abrirChat(t);
    await t.tap(find.byKey(const Key('chat_dictar')));
    await esperar(t);
    expect(find.byTooltip('Dejar de dictar'), findsOneWidget);
    voz.alOir!('hoy me fue');
    voz.alOir!('hoy me fue bien');
    await esperar(t);
    expect(find.text('hoy me fue bien'), findsOneWidget);
    voz.alTerminar!();
    await esperar(t);
    expect(find.byTooltip('Dictar por voz'), findsOneWidget);
    await t.tap(find.byKey(const Key('chat_enviar')));
    await esperar(t);
    expect(enviados.single, {'texto': 'hoy me fue bien'});
  });

  testWidgets('sin permiso de micrófono avisa', (t) async {
    voz = VozFalsa(permiteDictado: false);
    await abrirChat(t);
    await t.tap(find.byKey(const Key('chat_dictar')));
    await esperar(t);
    expect(find.textContaining('No se pudo usar el micrófono'), findsOneWidget);
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
