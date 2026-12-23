import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

Map<String, dynamic> chat({bool yo = false, bool otro = false, String papel = 'paciente', bool permiso = false}) => {
  'relacion_id': 4,
  'papel': papel,
  'con': papel == 'paciente' ? 'Laura Ríos' : 'Ana',
  'yo_acepte': yo,
  'otro_acepto': otro,
  'activo': yo && otro,
  'ultimo': null,
  'ultimo_en': null,
  'sin_leer': 0,
  'permiso_chats': permiso,
};

void main() {
  late ServidorFalso srv;
  late Sesion sesion;
  late List<(String, Object?)> enviados;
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
    srv.on('GET /notificaciones', (_) => {
      'sin_leer': 2,
      'notificaciones': [
        {'id': 1, 'tipo': 'cita', 'titulo': 'Nueva cita', 'cuerpo': 'Kevin agendó', 'leida': false, 'fecha': '2026-12-23T16:00:00'},
        {'id': 2, 'tipo': 'mensaje', 'titulo': 'Mensaje nuevo', 'cuerpo': 'Laura te escribió', 'leida': false, 'fecha': '2026-12-23T16:01:00'},
      ],
    });
    srv.on('POST /notificaciones/leer', (_) {
      enviados.add(('leer', null));
      return {'sin_leer': 0, 'notificaciones': []};
    });
  });

  Future<void> abrir(WidgetTester t) async {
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
  }

  testWidgets('la campana muestra los avisos sin leer y los marca como leídos', (t) async {
    await abrir(t);
    expect(find.byTooltip('Avisos: 2 sin leer'), findsOneWidget);
    await t.tap(find.byKey(const Key('campana')));
    await esperar(t);
    expect(find.text('Nueva cita'), findsOneWidget);
    expect(find.text('Laura te escribió'), findsOneWidget);
    expect(enviados.single.$1, 'leer');
  });

  testWidgets('chat con psicólogo: abrir, compartir chats con Rayito y mandar mensaje', (t) async {
    var c = chat(otro: true);
    final mensajes = <Map<String, dynamic>>[];
    srv.on('GET /chats-psicologo', (_) => [c]);
    srv.on('PUT /chats-psicologo/4/aceptar', (r) {
      enviados.add(('aceptar', ServidorFalso.cuerpo(r)));
      c = chat(yo: true, otro: true);
      return c;
    });
    srv.on('PUT /chats-psicologo/4/permiso-rayito', (r) {
      enviados.add(('permiso', ServidorFalso.cuerpo(r)));
      c = {...c, 'permiso_chats': true};
      return c;
    });
    srv.on('GET /chats-psicologo/4/mensajes', (_) => mensajes);
    srv.on('POST /chats-psicologo/4/mensajes', (r) {
      final m = {'id': 1, 'mio': true, 'texto': ServidorFalso.cuerpo(r)['texto'], 'fecha': '2026-12-23T16:00:00'};
      mensajes.add(m);
      return m;
    });
    await abrir(t);
    await t.tap(find.text('Chat'));
    await esperar(t);
    await t.tap(find.byTooltip('Chat con tu psicólogo'));
    await esperar(t);
    expect(find.text('Laura Ríos quiere abrir el chat'), findsOneWidget);
    await t.tap(find.text('Abrir chat'));
    await esperar(t);
    expect(enviados.last.$2, {'acepto': true});
    await t.tap(find.text('Compartir chats con Rayito'));
    await esperar(t);
    expect(enviados.last.$2, {'chats': true});
    await t.tap(find.text('Laura Ríos'));
    await esperar(t);
    expect(find.textContaining('no es para emergencias'), findsOneWidget);
    await t.enterText(find.byKey(const Key('psi_chat_entrada')), 'Hola doctora');
    await t.tap(find.byKey(const Key('psi_chat_enviar')));
    await esperar(t);
    expect(find.text('Hola doctora'), findsOneWidget);
  });

  testWidgets('admin: revisa respuestas de Rayito y mensajes marcados', (t) async {
    rol = 'admin';
    srv.on('GET /avatar', (_) => {'tipo_base': 'animal', 'configuracion': {}});
    srv.on('GET /animo', (_) => []);
    srv.on('GET /admin/psicologos', (_) => []);
    var reportes = [
      {'id': 3, 'motivo': 'riesgosa', 'comentario': null, 'respuesta_rayito': 'Respuesta rara', 'nivel_riesgo': 'sin_riesgo', 'fecha': '2026-12-23T16:00:00'},
    ];
    srv.on('GET /admin/reportes-rayito', (_) => reportes);
    srv.on('POST /admin/reportes-rayito/3/revisado', (_) {
      reportes = [];
      return ServidorFalso.vacio();
    });
    srv.on('GET /admin/mensajes-marcados', (_) => [
      {'id': 9, 'emisor': 'psicologo', 'motivo': 'pago fuera de la app', 'texto': 'Deposítame', 'fecha': '2026-12-23T16:00:00'},
    ]);
    await abrir(t);
    await t.tap(find.text('Perfil'));
    await esperar(t);
    await t.tap(find.text('Administración'));
    await esperar(t);
    await t.ensureVisible(find.widgetWithText(Tab, 'Rayito'));
    await t.pump();
    await t.tap(find.widgetWithText(Tab, 'Rayito'));
    await esperar(t);
    expect(find.text('Respuesta rara'), findsOneWidget);
    await t.tap(find.text('Marcar como revisado'));
    await esperar(t);
    expect(find.text('No hay respuestas de Rayito reportadas.'), findsOneWidget);
    await t.ensureVisible(find.widgetWithText(Tab, 'Mensajes'));
    await t.pump();
    await t.tap(find.widgetWithText(Tab, 'Mensajes'));
    await esperar(t);
    expect(find.text('pago fuera de la app · lo escribió el psicologo'), findsOneWidget);
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
