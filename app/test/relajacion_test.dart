import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:aurora/pantallas/relajacion/respiracion.dart';
import 'package:aurora/pantallas/relajacion/sentidos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

void main() {
  test('la pauta 4-2-6 cambia de fase en el segundo correcto', () {
    expect(pautaAurora.enSegundo(0), (FaseRespiracion.inhala, 4));
    expect(pautaAurora.enSegundo(3), (FaseRespiracion.inhala, 1));
    expect(pautaAurora.enSegundo(4), (FaseRespiracion.sosten, 2));
    expect(pautaAurora.enSegundo(6), (FaseRespiracion.exhala, 6));
    expect(pautaAurora.enSegundo(11), (FaseRespiracion.exhala, 1));
    expect(pautaAurora.enSegundo(12), (FaseRespiracion.inhala, 4)); // empieza otro ciclo
  });

  Future<void> sola(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(1200, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: w));
  }

  testWidgets('globo de respiración: guía las fases y termina al minuto', (t) async {
    await sola(t, const RespiracionPantalla());
    await t.tap(find.byKey(const Key('respiracion_boton')));
    await t.pump();
    expect(find.text('Inhala despacio'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(find.text('Sostén el aire'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Exhala suavemente'), findsOneWidget);
    expect(find.text('Quedan 0:54'), findsOneWidget);
    for (var i = 0; i < 54; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await t.pump(const Duration(seconds: 2));
    expect(find.text('¡Muy bien! ¿Cómo te sientes ahora?'), findsOneWidget);
    expect(find.text('Otra vez'), findsOneWidget);
  });

  testWidgets('globo de respiración: se puede terminar antes', (t) async {
    await sola(t, const RespiracionPantalla());
    await t.tap(find.text('3 min'));
    await t.pump();
    await t.tap(find.byKey(const Key('respiracion_boton')));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Quedan 2:59'), findsOneWidget);
    await t.tap(find.text('Terminar'));
    await t.pump(const Duration(seconds: 3));
    expect(find.text('Empezar'), findsOneWidget);
  });

  testWidgets('5-4-3-2-1 recorre los cinco sentidos', (t) async {
    await sola(t, const SentidosPantalla());
    expect(find.text('Nombra 5 cosas que puedes ver'), findsOneWidget);
    for (var i = 0; i < pasosSentidos.length; i++) {
      await t.tap(find.byKey(const Key('sentidos_siguiente')));
      await t.pump();
    }
    expect(find.text('¡Lo lograste!'), findsOneWidget);
  });

  group('dentro de la app', () {
    late ServidorFalso srv;
    late Sesion sesion;

    setUp(() {
      srv = ServidorFalso();
      final almacen = AlmacenEnMemoria()
        ..datos['access_token'] = 'A'
        ..datos['refresh_token'] = 'R';
      sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
      srv.on('GET /auth/yo', (_) => usuario);
      srv.on('GET /cuenta/estado', (_) => estado('listo'));
      srv.on('GET /emergencia/datos-sin-conexion', (_) => {'linea_crisis': linea, 'contactos': [], 'texto_sms': 'x'});
      srv.on('GET /animo/resumen', (_) => {'dias': 7, 'registros': 0, 'promedio': null, 'ultimo': null});
      srv.on('GET /chat/conversaciones', (_) => []);
      srv.on('GET /cuenta/uso', (_) => {'mensajes_enviados': 20, 'mensajes_restantes': 0, 'minutos_juego': 0});
    });

    Future<void> abrir(WidgetTester t) async {
      t.view.physicalSize = const Size(1200, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await sesion.iniciar();
      await t.pumpWidget(AuroraApp(sesion: sesion, lanzador: LanzadorFalso(), ubicador: const UbicadorFalso(), recordatorios: RecordatoriosFalsos(disponible: false)));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
    }

    testWidgets('la pestaña Juegos abre el globo de respiración', (t) async {
      await abrir(t);
      await t.tap(find.text('Juegos'));
      await esperar(t);
      expect(find.text('Memorama de emociones'), findsOneWidget);
      await t.tap(find.text('Globo de respiración'));
      await esperar(t);
      expect(find.byKey(const Key('respiracion_boton')), findsOneWidget);
    });

    testWidgets('el ejercicio del día está en Inicio', (t) async {
      await abrir(t);
      await t.tap(find.byKey(const Key('ejercicio_dia')));
      await esperar(t);
      expect(find.text('Globo de respiración'), findsOneWidget);
    });

    testWidgets('en el chat: sin mensajes quedan los ejercicios, y "Necesito calmarme" abre la respiración',
        (t) async {
      await abrir(t);
      await t.tap(find.text('Chat'));
      await esperar(t);
      expect(find.byKey(const Key('chat_limite')), findsOneWidget);
      await t.tap(find.text('Necesito calmarme'));
      await esperar(t);
      expect(find.byKey(const Key('respiracion_boton')), findsOneWidget);
    });
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
