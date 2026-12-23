import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

final perfilAprobado = {
  'id': 7,
  'nombre': 'Laura Ríos',
  'cedula': '12345678',
  'especialidad': 'Duelo',
  'descripcion': null,
  'precio_mxn': 450.0,
  'modalidad': 'videollamada',
  'direccion_consultorio': null,
  'municipio': 'Tepic',
  'duracion_cita_min': 50,
  'estado': 'aprobado',
  'motivo_rechazo': null,
};

void main() {
  late ServidorFalso srv;
  late Sesion sesion;
  late List<(String, Object?)> enviados;
  late RecordatoriosFalsos rec;
  var rol = 'usuario';
  Object? perfil;

  setUp(() {
    rec = RecordatoriosFalsos(disponible: false);
    srv = ServidorFalso();
    enviados = [];
    rol = 'usuario';
    perfil = null;
    final almacen = AlmacenEnMemoria()
      ..datos['access_token'] = 'A'
      ..datos['refresh_token'] = 'R';
    sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
    srv.on('GET /auth/yo', (_) => {...usuario, 'rol': rol});
    srv.on('GET /cuenta/estado', (_) => estado('listo'));
    srv.on('GET /avatar', (_) => {'tipo_base': 'animal', 'configuracion': {}});
    srv.on('GET /animo', (_) => []);
    srv.on('GET /psicologos/especialidades', (_) => ['Ansiedad y depresión', 'Duelo']);
    srv.on('GET /psicologos/yo', (_) => perfil ?? ServidorFalso.error(404, 'No tienes perfil de psicólogo'));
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
        recordatorios: rec,
      ),
    );
    await esperar(t);
    await t.tap(find.text('Perfil'));
    await esperar(t);
  }

  testWidgets('un usuario manda su solicitud para ser psicólogo', (t) async {
    srv.on('POST /psicologos/solicitud', (r) {
      final c = ServidorFalso.cuerpo(r);
      enviados.add(('solicitud', c));
      perfil = {...perfilAprobado, ...c, 'estado': 'pendiente'};
      return perfil;
    });
    await abrirPerfil(t);
    await t.tap(find.text('Soy psicólogo'));
    await esperar(t);
    await t.tap(find.text('Llenar mi solicitud'));
    await esperar(t);
    await t.enterText(find.byKey(const Key('psi_cedula')), '123');
    await t.tap(find.byKey(const Key('psi_enviar')));
    await t.pump();
    expect(find.text('Son 7 u 8 números'), findsOneWidget);
    expect(find.text('Elige tu especialidad'), findsOneWidget);
    await t.enterText(find.byKey(const Key('psi_cedula')), '12345678');
    await t.tap(find.byKey(const Key('psi_especialidad')));
    await esperar(t);
    await t.tap(find.text('Duelo').last);
    await esperar(t);
    await t.enterText(find.byKey(const Key('psi_precio')), '450');
    await t.ensureVisible(find.byKey(const Key('psi_enviar')));
    await t.tap(find.byKey(const Key('psi_enviar')));
    await esperar(t);
    final c = enviados.single.$2 as Map<String, dynamic>;
    expect(c['cedula'], '12345678');
    expect(c['especialidad'], 'Duelo');
    expect(c['precio_mxn'], 450.0);
    expect(c['modalidad'], 'videollamada');
    expect(c['direccion_consultorio'], isNull);
    expect(find.textContaining('está en revisión'), findsOneWidget);
  });

  testWidgets('rechazado: muestra el motivo', (t) async {
    perfil = {...perfilAprobado, 'estado': 'rechazado', 'motivo_rechazo': 'La cédula no coincide'};
    await abrirPerfil(t);
    await t.tap(find.text('Soy psicólogo'));
    await esperar(t);
    expect(find.textContaining('La cédula no coincide'), findsOneWidget);
  });

  testWidgets('panel: cerrar una cita, rechazar a un paciente y ver alertas', (t) async {
    rol = 'psicologo';
    perfil = perfilAprobado;
    srv.on(
      'GET /citas',
      (r) => [
        {
          'id': 3,
          'psicologo_id': 7,
          'psicologo_nombre': 'Laura Ríos',
          'paciente_nombre': 'Kevin',
          'inicio': '2026-01-04T16:00:00',
          'fin': '2026-01-04T16:50:00',
          'inicio_local': '2026-01-04T09:00:00',
          'modalidad': 'videollamada',
          'direccion_consultorio': null,
          'estado': 'agendada',
          'cancelada_por': null,
          'precio_mxn': 450.0,
          'pago_estado': 'sin_pago',
          'relacion_estado': 'activa',
          'motivo_rechazo': null,
          'calificada': false,
          'tiene_nota': false,
        },
      ],
    );
    srv.on('POST /citas/3/cerrar', (r) {
      enviados.add(('cerrar', ServidorFalso.cuerpo(r)));
      return {};
    });
    srv.on(
      'GET /psicologos/yo/pacientes',
      (_) => [
        {'relacion_id': 9, 'nombre': 'Ana', 'estado': 'pendiente', 'permiso_animo': false, 'proxima_cita': null},
      ],
    );
    srv.on('POST /psicologos/yo/pacientes/9/respuesta', (r) {
      enviados.add(('respuesta', ServidorFalso.cuerpo(r)));
      return {'relacion_id': 9, 'nombre': 'Ana', 'estado': 'rechazada', 'permiso_animo': false, 'proxima_cita': null};
    });
    srv.on('GET /psicologos/yo/disponibilidad', (_) => []);
    srv.on('GET /psicologos/yo/bloqueos', (_) => []);
    srv.on(
      'GET /psicologos/yo/alertas',
      (_) => [
        {'id': 1, 'paciente': 'Kevin', 'nivel': 'muy_alto', 'origen': 'boton', 'fecha': '2026-12-15T18:00:00'},
      ],
    );
    await abrirPerfil(t);
    await t.tap(find.text('Panel del psicólogo'));
    await esperar(t);
    await t.tap(find.text('Realizada'));
    await esperar(t);
    expect(enviados.last.$1, 'cerrar');
    expect(enviados.last.$2, {'resultado': 'completada'});

    await t.ensureVisible(find.widgetWithText(Tab, 'Pacientes'));

    await t.pump();

    await t.tap(find.widgetWithText(Tab, 'Pacientes'));
    await esperar(t);
    await t.tap(find.text('No puedo atenderlo'));
    await esperar(t);
    await t.tap(find.text('Mi agenda está llena'));
    await t.pump();
    await t.tap(find.text('Confirmar'));
    await esperar(t);
    expect(enviados.last.$2, {'aceptar': false, 'razon': 'agenda_llena'});

    await t.ensureVisible(find.widgetWithText(Tab, 'Alertas'));

    await t.pump();

    await t.tap(find.widgetWithText(Tab, 'Alertas'));
    await esperar(t);
    await esperar(t);
    expect(find.textContaining('Riesgo muy alto · Botón de emergencia'), findsOneWidget);
    expect(rec.citas['psicologo'], [3]); // aviso antes de la cita (RF13)
  });

  testWidgets('admin: aprueba y rechaza con motivo', (t) async {
    rol = 'admin';
    srv.on(
      'GET /admin/psicologos',
      (_) => [
        {...perfilAprobado, 'estado': 'pendiente', 'correo': 'laura@x.mx', 'telefono': null},
      ],
    );
    srv.on('POST /admin/psicologos/7/decision', (r) {
      enviados.add(('decision', ServidorFalso.cuerpo(r)));
      return {};
    });
    await abrirPerfil(t);
    await t.tap(find.text('Administración'));
    await esperar(t);
    expect(find.text('Cédula: 12345678'), findsOneWidget);
    await t.tap(find.text('Rechazar'));
    await esperar(t);
    await t.enterText(find.byKey(const Key('admin_motivo')), 'No coincide');
    await t.tap(find.text('Rechazar').last);
    await esperar(t);
    expect(enviados.last.$2, {'aprobar': false, 'motivo': 'No coincide'});
    await t.tap(find.text('Aprobar'));
    await esperar(t);
    expect(enviados.last.$2, {'aprobar': true});
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
