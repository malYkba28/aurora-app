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
  late List<Object?> enviados;
  var rol = 'usuario';

  setUp(() {
    srv = ServidorFalso();
    enviados = [];
    rol = 'usuario';
    final almacen = AlmacenEnMemoria()
      ..datos['access_token'] = 'A'
      ..datos['refresh_token'] = 'R';
    sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
    srv.on('GET /auth/yo', (_) => {...usuario, 'rol': rol});
    srv.on('GET /cuenta/estado', (_) => estado('listo'));
    srv.on('GET /chat/conversaciones', (_) => []);
    srv.on('GET /cuenta/uso', (_) => {'mensajes_enviados': 0, 'mensajes_restantes': 20, 'minutos_juego': 0});
    srv.on('GET /notificaciones', (_) => {'sin_leer': 0, 'notificaciones': []});
    srv.on('GET /avatar', (_) => {'tipo_base': 'animal', 'configuracion': {}});
    srv.on('GET /animo', (_) => []);
    srv.on(
      'GET /ayuda/preguntas',
      (_) => [
        {'pregunta': '¿Aurora sustituye a un psicólogo?', 'respuesta': 'No. Aurora te acompaña.'},
      ],
    );
  });

  Future<void> abrirPerfil(WidgetTester t) async {
    t.view.physicalSize = const Size(1200, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await sesion.iniciar();
    await t.pumpWidget(
      AuroraApp(
        sesion: sesion,
        lanzador: LanzadorFalso(),
        ubicador: const UbicadorFalso(),
        recordatorios: RecordatoriosFalsos(disponible: false),
      ),
    );
    await esperar(t);
    await t.tap(find.text('Perfil'));
    await esperar(t);
  }

  testWidgets('ayuda: lee las preguntas frecuentes y manda un mensaje a soporte', (t) async {
    final mios = <Map<String, dynamic>>[
      {
        'id': 1,
        'tema': 'citas',
        'mensaje': 'No puedo agendar',
        'respuesta': 'Ya quedó',
        'estado': 'respondido',
        'fecha': '2026-12-22T16:00:00',
        'respondido_en': '2026-12-22T18:00:00',
      },
    ];
    srv.on('GET /soporte', (_) => mios);
    srv.on('POST /soporte', (r) {
      final c = ServidorFalso.cuerpo(r);
      enviados.add(c);
      return {
        'id': 2,
        ...c,
        'respuesta': null,
        'estado': 'abierto',
        'fecha': '2026-12-23T16:00:00',
        'respondido_en': null,
      };
    });
    await abrirPerfil(t);
    await t.ensureVisible(find.text('Ayuda y soporte'));
    await t.tap(find.text('Ayuda y soporte'));
    await esperar(t);
    await t.tap(find.text('¿Aurora sustituye a un psicólogo?'));
    await esperar(t);
    expect(find.text('No. Aurora te acompaña.'), findsOneWidget);
    expect(find.text('Ya quedó'), findsOneWidget);
    await t.enterText(find.byKey(const Key('soporte_mensaje')), 'Hola');
    await t.ensureVisible(find.byKey(const Key('soporte_enviar')));
    await t.tap(find.byKey(const Key('soporte_enviar')));
    await esperar(t);
    expect(enviados, isEmpty);
    await t.enterText(find.byKey(const Key('soporte_mensaje')), 'La app se cierra sola');
    await t.tap(find.byKey(const Key('soporte_enviar')));
    await esperar(t);
    expect(enviados.single, {'tema': 'app', 'mensaje': 'La app se cierra sola'});
    expect(find.text('Esperando respuesta'), findsOneWidget);
  });

  testWidgets('admin: ve psicólogos que rechazan de más (RF49)', (t) async {
    rol = 'admin';
    srv.on('GET /admin/psicologos', (_) => []);
    srv.on('GET /admin/reportes-rayito', (_) => []);
    srv.on('GET /admin/mensajes-marcados', (_) => []);
    srv.on('GET /admin/soporte', (_) => []);
    srv.on('GET /admin/rechazos', (_) => [
      {
        'psicologo_id': 7,
        'nombre': 'Laura Ríos',
        'correo': 'laura@x.mx',
        'pacientes_nuevos': 8,
        'rechazados': 6,
        'razones': {'agenda_llena': 5, 'otra': 1},
      },
    ]);
    await abrirPerfil(t);
    await t.tap(find.text('Administración'));
    await esperar(t);
    await t.ensureVisible(find.widgetWithText(Tab, 'Rechazos'));
    await t.pump();
    await t.tap(find.widgetWithText(Tab, 'Rechazos'));
    await esperar(t);
    expect(find.text('Laura Ríos'), findsOneWidget);
    expect(find.textContaining('Rechazó a 6 de 8 pacientes nuevos'), findsOneWidget);
    expect(find.textContaining('Otra razón: 1'), findsOneWidget);
  });

  testWidgets('admin: responde un mensaje de soporte', (t) async {
    rol = 'admin';
    srv.on('GET /admin/psicologos', (_) => []);
    srv.on('GET /admin/reportes-rayito', (_) => []);
    srv.on('GET /admin/mensajes-marcados', (_) => []);
    var pendientes = <Map<String, dynamic>>[
      {
        'id': 5,
        'tema': 'app',
        'mensaje': 'Se cierra sola',
        'respuesta': null,
        'estado': 'abierto',
        'fecha': '2026-12-23T16:00:00',
        'respondido_en': null,
        'usuario': 'Ana',
        'correo': 'ana@x.mx',
      },
    ];
    srv.on('GET /admin/soporte', (_) => pendientes);
    srv.on('POST /admin/soporte/5/respuesta', (r) {
      enviados.add(ServidorFalso.cuerpo(r));
      pendientes = [];
      return {'id': 5};
    });
    await abrirPerfil(t);
    await t.tap(find.text('Administración'));
    await esperar(t);
    await t.ensureVisible(find.widgetWithText(Tab, 'Soporte'));
    await t.pump();
    await t.tap(find.widgetWithText(Tab, 'Soporte'));
    await esperar(t);
    expect(find.text('Ana · ana@x.mx'), findsOneWidget);
    await t.tap(find.text('Responder'));
    await esperar(t);
    await t.enterText(find.byKey(const Key('soporte_respuesta')), 'Actualiza la app');
    await t.tap(find.text('Enviar'));
    await esperar(t);
    expect(enviados.single, {'respuesta': 'Actualiza la app'});
    expect(find.text('No hay mensajes de soporte pendientes.'), findsOneWidget);
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
