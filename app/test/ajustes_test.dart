import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/ajustes.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:aurora/widgets/caritas.dart';
import 'package:aurora/widgets/rayito.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'agenda_test.dart' show cita, laura;
import 'arnes.dart';
import 'juegos_test.dart' show estadoJuegos;
import 'servidor_falso.dart';

void main() {
  late ServidorFalso srv;
  late AlmacenEnMemoria almacen;
  late Sesion sesion;
  late VozFalsa voz;
  late SonidoFalso sonido;

  setUp(() {
    srv = ServidorFalso();
    voz = VozFalsa();
    sonido = SonidoFalso();
    almacen = AlmacenEnMemoria()
      ..datos['access_token'] = 'A'
      ..datos['refresh_token'] = 'R';
    sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
    srv.on('GET /auth/yo', (_) => usuario);
    srv.on('GET /cuenta/estado', (_) => estado('listo'));
    srv.on('GET /notificaciones', (_) => {'sin_leer': 3, 'notificaciones': []});
    srv.on('GET /animo/resumen', (_) => {'dias': 7, 'registros': 1, 'promedio': 4.0, 'ultimo': null});
    srv.on(
      'GET /animo',
      (_) => [
        {'id': 1, 'valor': 4, 'etiqueta': 'bien', 'nota': null, 'creado_en': '2026-12-22T15:00:00'},
      ],
    );
    srv.on(
      'GET /chat/conversaciones',
      (_) => [
        {'id': 3, 'iniciada_en': '2026-12-22T17:00:00'},
      ],
    );
    srv.on(
      'GET /chat/conversaciones/3/mensajes',
      (_) => [
        {'id': 1, 'emisor': 'usuario', 'texto': 'Hola, hoy me sentí cansado', 'creado_en': '2026-12-22T17:00:00'},
        {'id': 2, 'emisor': 'rayito', 'texto': 'Gracias por contarme. ¿Qué pasó?', 'creado_en': '2026-12-22T17:00:05'},
      ],
    );
    srv.on('GET /cuenta/uso', (_) => {'mensajes_enviados': 2, 'mensajes_restantes': 18, 'minutos_juego': 0});
    srv.on('GET /psicologos/especialidades', (_) => ['Ansiedad y depresión']);
    srv.on('GET /psicologos', (_) => [laura]);
    srv.on('GET /citas', (_) => [cita(1, 'confirmada')]);
    srv.on('GET /juegos/estado', (_) => estadoJuegos());
    srv.on(
      'GET /avatar',
      (_) => {
        'tipo_base': 'animal',
        'configuracion': {'color': '#B8A9E0'},
      },
    );
  });

  Future<Ajustes> abrir(WidgetTester t, {double escala = 1.0, bool movimiento = false}) async {
    // Celular chico: 360 x 780 puntos.
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    almacen.datos['ajuste_texto'] = '$escala';
    if (movimiento) almacen.datos['ajuste_movimiento'] = 'si';
    final ajustes = Ajustes(almacen);
    await sesion.iniciar();
    await t.pumpWidget(
      AuroraApp(
        sesion: sesion,
        lanzador: LanzadorFalso(),
        ubicador: const UbicadorFalso(),
        recordatorios: RecordatoriosFalsos(disponible: false),
        voz: voz,
        ajustes: ajustes,
        sonido: sonido,
      ),
    );
    await esperar(t);
    return ajustes;
  }

  testWidgets('ajustes: letra, contraste y movimiento se guardan en el celular', (t) async {
    final a = await abrir(t);
    await t.tap(find.text('Perfil'));
    await esperar(t);
    await t.ensureVisible(find.text('Ajustes y accesibilidad'));
    await t.tap(find.text('Ajustes y accesibilidad'));
    await esperar(t);
    await t.tap(find.text('Enorme'));
    await esperar(t);
    expect(a.escalaTexto, 1.3);
    expect(almacen.datos['ajuste_texto'], '1.3');
    final contexto = t.element(find.text('Así se verán los textos de Aurora.'));
    expect(MediaQuery.textScalerOf(contexto).scale(10), closeTo(13, 0.01));
    await t.ensureVisible(find.byKey(const Key('ajuste_contraste')));
    await t.tap(find.byKey(const Key('ajuste_contraste')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('ajuste_movimiento')));
    await t.tap(find.byKey(const Key('ajuste_movimiento')));
    await t.pump();
    await esperar(t);
    expect(almacen.datos['ajuste_contraste'], 'si');
    expect(almacen.datos['ajuste_movimiento'], 'si');
    final despues = t.element(find.byKey(const Key('ajuste_movimiento')));
    expect(MediaQuery.disableAnimationsOf(despues), isTrue);
    expect(Theme.of(despues).cardTheme.shape, isA<RoundedRectangleBorder>());
    expect((Theme.of(despues).cardTheme.shape! as RoundedRectangleBorder).side.width, 1.5);
  });

  testWidgets('los ajustes guardados se cargan al abrir la app', (t) async {
    almacen.datos['ajuste_contraste'] = 'si';
    final a = await abrir(t, escala: 1.15, movimiento: true);
    expect(a.escalaTexto, 1.15);
    expect(a.altoContraste, isTrue);
    expect(a.menosMovimiento, isTrue);
  });

  testWidgets('sonido: volumen de música y efectos por separado', (t) async {
    final a = await abrir(t);
    expect(a.volumenMusica, 0.5);
    await t.tap(find.text('Perfil'));
    await esperar(t);
    await t.ensureVisible(find.text('Ajustes y accesibilidad'));
    await t.tap(find.text('Ajustes y accesibilidad'));
    await esperar(t);
    final musica = find.byKey(const Key('ajuste_musica'));
    await t.scrollUntilVisible(musica, 150, scrollable: find.byType(Scrollable).last);
    await t.pump();
    await t.drag(musica, const Offset(-600, 0)); // hasta la izquierda: apagada
    await esperar(t);
    expect(a.volumenMusica, 0);
    expect(almacen.datos['ajuste_musica'], '0.00');
    expect(find.text('Apagado'), findsOneWidget);
    final efectos = find.byKey(const Key('ajuste_efectos'));
    await t.scrollUntilVisible(efectos, 150, scrollable: find.byType(Scrollable).last);
    await t.pump();
    await t.drag(efectos, const Offset(600, 0));
    await esperar(t);
    expect(a.volumenEfectos, 1);
    expect(almacen.datos['ajuste_efectos'], '1.00');
    expect(sonido.efectos, ['exito']); // suena para escuchar cómo quedó
  });

  testWidgets('colores para daltonismo: cambian las caritas y se guardan', (t) async {
    final a = await abrir(t);
    Color colorDe(int v) => t.widget<Icon>(find.byIcon(caritas[v]!.$1).first).color!;
    expect(colorDe(1), caritas[1]!.$3);
    await t.tap(find.text('Perfil'));
    await esperar(t);
    await t.ensureVisible(find.text('Ajustes y accesibilidad'));
    await t.tap(find.text('Ajustes y accesibilidad'));
    await esperar(t);
    await t.ensureVisible(find.byKey(const Key('ajuste_daltonismo')));
    await t.tap(find.byKey(const Key('ajuste_daltonismo')));
    await esperar(t);
    expect(a.daltonismo, isTrue);
    expect(almacen.datos['ajuste_daltonismo'], 'si');
    await t.pageBack();
    await esperar(t);
    await t.tap(find.text('Inicio'));
    await esperar(t);
    expect(colorDe(1), coloresDaltonismo[1]);
    expect(colorDe(5), coloresDaltonismo[5]);
  });

  testWidgets('modo oscuro: se elige en Ajustes, se guarda y cambia los colores', (t) async {
    final a = await abrir(t);
    await t.tap(find.text('Perfil'));
    await esperar(t);
    await t.ensureVisible(find.text('Ajustes y accesibilidad'));
    await t.tap(find.text('Ajustes y accesibilidad'));
    await esperar(t);
    await t.tap(find.text('Oscuro'));
    await esperar(t);
    expect(a.tema, 'oscuro');
    expect(almacen.datos['ajuste_tema'], 'oscuro');
    final c = t.element(find.text('Así se verán los textos de Aurora.'));
    expect(Theme.of(c).brightness, Brightness.dark);
    await t.tap(find.text('Auto'));
    await esperar(t);
    expect(almacen.datos['ajuste_tema'], 'sistema');
  });

  testWidgets('modo oscuro con letra grande: las 5 pestañas se ven sin errores', (t) async {
    almacen.datos['ajuste_tema'] = 'oscuro';
    await abrir(t, escala: 1.3, movimiento: true);
    for (final pestana in ['Chat', 'Agenda', 'Juegos', 'Perfil', 'Inicio']) {
      await t.tap(find.text(pestana).last);
      await esperar(t);
      expect(Theme.of(t.element(find.text(pestana).last)).brightness, Brightness.dark);
    }
  });

  // Con la letra más grande, en un celular chico, ninguna pestaña debe desbordarse.
  for (final escala in [1.15, 1.3]) {
    testWidgets('letra ${Ajustes.tamanosTexto[escala]}: las 5 pestañas caben en 360 puntos', (t) async {
      await abrir(t, escala: escala, movimiento: true);
      expect(find.byType(Rayito), findsWidgets);
      for (final pestana in ['Chat', 'Agenda', 'Juegos', 'Perfil', 'Inicio']) {
        await t.tap(find.text(pestana).last);
        await esperar(t);
        expect(t.takeException(), isNull, reason: pestana);
      }
    });
  }
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
