import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:aurora/servicios/recordatorios.dart';
import 'package:aurora/widgets/grafica_animo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

Map<String, dynamic> reg(int valor, String utc) => {'id': 1, 'valor': valor, 'etiqueta': '', 'nota': null, 'creado_en': utc};

void main() {
  test('la hora del recordatorio se lee y se escribe', () {
    expect(Hora.leer('20:05'), const Hora(20, 5));
    expect(const Hora(8, 0).toString(), '08:00');
    expect(Hora.leer('25:00'), isNull);
    expect(Hora.leer(null), isNull);
  });

  test('el recordatorio toca hoy si la hora no ha pasado, si no mañana', () {
    final ahora = DateTime(2026, 12, 15, 18, 30);
    expect(siguienteVez(const Hora(20, 0), ahora), DateTime(2026, 12, 15, 20, 0));
    expect(siguienteVez(const Hora(9, 0), ahora), DateTime(2026, 12, 16, 9, 0));
    expect(siguienteVez(const Hora(18, 30), ahora), DateTime(2026, 12, 16, 18, 30));
  });

  test('la gráfica promedia por día y deja vacíos los días sin registro', () {
    final hoy = DateTime.now();
    String utc(DateTime local) => local.toUtc().toIso8601String().replaceAll('Z', '').split('.').first;
    final registros = [
      reg(2, utc(DateTime(hoy.year, hoy.month, hoy.day, 9))),
      reg(4, utc(DateTime(hoy.year, hoy.month, hoy.day, 20))),
      reg(5, utc(DateTime(hoy.year, hoy.month, hoy.day - 2, 12))),
      reg(1, utc(DateTime(hoy.year, hoy.month, hoy.day - 30, 12))), // fuera de las 2 semanas
    ];
    final p = promediosPorDia(registros, hoy);
    expect(p.length, 14);
    expect(p.last, 3.0);
    expect(p[11], 5.0);
    expect(p.where((v) => v != null).length, 2);
  });

  group('en Perfil', () {
    late ServidorFalso srv;
    late AlmacenEnMemoria almacen;
    late Sesion sesion;
    late RecordatoriosFalsos rec;

    setUp(() {
      srv = ServidorFalso();
      almacen = AlmacenEnMemoria()
        ..datos['access_token'] = 'A'
        ..datos['refresh_token'] = 'R';
      sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
      rec = RecordatoriosFalsos();
      srv.on('GET /auth/yo', (_) => usuario);
      srv.on('GET /cuenta/estado', (_) => estado('listo'));
      srv.on('GET /emergencia/datos-sin-conexion', (_) => {'linea_crisis': linea, 'contactos': [], 'texto_sms': 'x'});
      srv.on('GET /animo/resumen', (_) => {'dias': 7, 'registros': 0, 'promedio': null, 'ultimo': null});
      srv.on('GET /chat/conversaciones', (_) => []);
      srv.on('GET /cuenta/uso', (_) => {'mensajes_enviados': 0, 'mensajes_restantes': 20, 'minutos_juego': 0});
      srv.on('GET /avatar', (_) => {'tipo_base': 'animal', 'configuracion': {}});
      srv.on('GET /animo', (_) => [reg(4, '2026-12-15T15:00:00')]);
      srv.on('POST /auth/logout', (_) => ServidorFalso.vacio());
    });

    Future<void> abrirPerfil(WidgetTester t) async {
      t.view.physicalSize = const Size(1200, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await sesion.iniciar();
      await t.pumpWidget(AuroraApp(
          sesion: sesion, lanzador: LanzadorFalso(), ubicador: const UbicadorFalso(), recordatorios: rec));
      await esperar(t);
      await t.tap(find.text('Perfil'));
      await esperar(t);
    }

    testWidgets('muestra la gráfica de ánimo', (t) async {
      await abrirPerfil(t);
      expect(find.byType(GraficaAnimo), findsOneWidget);
    });

    testWidgets('activar el recordatorio pide la hora, lo programa y lo guarda', (t) async {
      await abrirPerfil(t);
      await t.tap(find.byKey(const Key('recordatorio_switch')));
      await esperar(t);
      await t.tap(find.text('OK'));
      await esperar(t);
      expect(rec.programado, const Hora(20, 0));
      expect(almacen.datos['recordatorio_animo'], '20:00');
      expect(find.text('Todos los días a las 20:00'), findsOneWidget);

      await t.tap(find.byKey(const Key('recordatorio_switch')));
      await esperar(t);
      expect(rec.programado, isNull);
      expect(almacen.datos.containsKey('recordatorio_animo'), isFalse);
    });

    testWidgets('sin permiso de notificaciones avisa y no queda activado', (t) async {
      rec.permiso = false;
      await abrirPerfil(t);
      await t.tap(find.byKey(const Key('recordatorio_switch')));
      await esperar(t);
      await t.tap(find.text('OK'));
      await esperar(t);
      expect(find.textContaining('permite las notificaciones'), findsOneWidget);
      expect(almacen.datos.containsKey('recordatorio_animo'), isFalse);
    });

    testWidgets('al cerrar sesión se cancela el recordatorio', (t) async {
      almacen.datos['recordatorio_animo'] = '08:30';
      await abrirPerfil(t);
      expect(find.text('Todos los días a las 08:30'), findsOneWidget);
      await t.drag(find.text('Mi ánimo'), const Offset(0, -1500)); // baja hasta el final del perfil
      await esperar(t);
      await t.tap(find.text('Cerrar sesión'));
      await esperar(t);
      expect(rec.cancelaciones, 1);
      expect(find.text('Crear cuenta'), findsOneWidget);
    });

    testWidgets('en la web no aparece el recordatorio', (t) async {
      rec = RecordatoriosFalsos(disponible: false);
      await abrirPerfil(t);
      expect(find.byKey(const Key('recordatorio_switch')), findsNothing);
    });
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
