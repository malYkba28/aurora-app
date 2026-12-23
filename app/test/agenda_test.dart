import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

final laura = {
  'id': 7,
  'nombre': 'Laura Ríos',
  'especialidad': 'Ansiedad y depresión',
  'descripcion': 'Terapia breve',
  'precio_mxn': 450.0,
  'modalidad': 'ambas',
  'municipio': 'Tepic',
  'direccion_consultorio': 'Av. México 10',
  'duracion_cita_min': 50,
  'calificacion': 4.5,
  'num_calificaciones': 2,
};

Map<String, dynamic> cita(
  int id,
  String estado, {
  String? motivo,
  bool calificada = false,
  String inicio = '2099-01-04T16:00:00',
}) => {
  'id': id,
  'psicologo_id': 7,
  'psicologo_nombre': 'Laura Ríos',
  'paciente_nombre': 'Kevin',
  'inicio': inicio,
  'fin': '2099-01-04T16:50:00',
  'inicio_local': '2099-01-04T09:00:00',
  'modalidad': 'presencial',
  'direccion_consultorio': 'Av. México 10',
  'estado': estado,
  'cancelada_por': estado == 'cancelada' ? 'psicologo' : null,
  'precio_mxn': 450.0,
  'pago_estado': 'sin_pago',
  'relacion_estado': motivo != null ? 'rechazada' : 'activa',
  'motivo_rechazo': motivo,
  'calificada': calificada,
  'tiene_nota': false,
};

void main() {
  late ServidorFalso srv;
  late Sesion sesion;
  late List<(String, Map<String, dynamic>?)> enviados;
  late List<Map<String, dynamic>> citas;
  late RecordatoriosFalsos rec;

  setUp(() {
    srv = ServidorFalso();
    enviados = [];
    citas = [];
    rec = RecordatoriosFalsos(disponible: false);
    final almacen = AlmacenEnMemoria()
      ..datos['access_token'] = 'A'
      ..datos['refresh_token'] = 'R';
    sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
    srv.on('GET /auth/yo', (_) => usuario);
    srv.on('GET /cuenta/estado', (_) => estado('listo'));
    srv.on('GET /psicologos/especialidades', (_) => ['Ansiedad y depresión', 'Duelo']);
    srv.on('GET /psicologos', (r) {
      enviados.add(('directorio', r.url.queryParameters));
      return r.url.queryParameters['especialidad'] == 'Duelo' ? [] : [laura];
    });
    srv.on(
      'GET /psicologos/7',
      (_) => {
        ...laura,
        'horario_semanal': [
          {'dia_semana': 0, 'hora_inicio': '09:00:00', 'hora_fin': '13:00:00'},
        ],
        'resenas': [
          {'estrellas': 5, 'comentario': 'Muy amable', 'fecha': '2026-12-01T10:00:00'},
        ],
      },
    );
    srv.on(
      'GET /psicologos/7/horarios',
      (_) => [
        {'inicio': '2099-01-04T16:00:00', 'inicio_local': '2099-01-04T09:00:00'},
        {'inicio': '2099-01-04T16:50:00', 'inicio_local': '2099-01-04T09:50:00'},
      ],
    );
    srv.on('GET /citas', (_) => citas);
  });

  Future<void> abrirAgenda(WidgetTester t) async {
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
    await t.tap(find.text('Agenda'));
    await esperar(t);
  }

  testWidgets('directorio con filtros', (t) async {
    await abrirAgenda(t);
    expect(find.text('Laura Ríos'), findsOneWidget);
    expect(find.textContaining('\$450 por cita'), findsOneWidget);
    await t.tap(find.text('Videollamada'));
    await esperar(t);
    expect(enviados.last.$2, {'orden': 'calificacion', 'modalidad': 'videollamada'});
    await t.tap(find.byKey(const Key('filtro_especialidad')));
    await esperar(t);
    await t.tap(find.text('Duelo').last);
    await esperar(t);
    expect(find.text('No hay psicólogos con esos filtros todavía.'), findsOneWidget);
  });

  testWidgets('agendar: pide la modalidad y manda el horario elegido', (t) async {
    srv.on('POST /citas', (r) {
      enviados.add(('agendar', ServidorFalso.cuerpo(r)));
      return cita(1, 'agendada');
    });
    await abrirAgenda(t);
    await t.tap(find.text('Laura Ríos'));
    await esperar(t);
    expect(find.text('Muy amable'), findsOneWidget);
    expect(find.text('Lunes: 09:00 a 13:00'), findsOneWidget);
    await t.tap(find.text('09:50'));
    await esperar(t);
    expect(find.textContaining('Primero elige'), findsOneWidget); // falta la modalidad
    await t.pump(const Duration(seconds: 5)); // se va el aviso
    await t.tap(find.byIcon(Icons.videocam_outlined));
    await t.pump();
    await t.tap(find.text('09:50'));
    await esperar(t);
    expect(find.textContaining('4 de enero, 09:50 h'), findsOneWidget);
    await t.tap(find.text('Confirmar'));
    await esperar(t);
    expect(enviados.last.$1, 'agendar');
    expect(enviados.last.$2, {'psicologo_id': 7, 'inicio': '2099-01-04T16:50:00', 'modalidad': 'videollamada'});
    expect(find.textContaining('¡Cita agendada!'), findsOneWidget);
    expect(rec.permisosPedidos, 1);
  });

  testWidgets('rechazado: ve otros psicólogos sugeridos (RF49)', (t) async {
    citas = [cita(3, 'cancelada', motivo: 'agenda_llena', inicio: '2026-12-02T16:00:00')];
    srv.on('GET /psicologos/7/sugerencias', (_) => [
      {...laura, 'id': 8, 'nombre': 'Marta Ruiz'},
    ]);
    await abrirAgenda(t);
    await t.tap(find.text('Mis citas'));
    await esperar(t);
    await t.tap(find.text('Ver otros psicólogos'));
    await esperar(t);
    expect(find.text('Otros psicólogos para ti'), findsOneWidget);
    expect(find.text('Marta Ruiz'), findsOneWidget);
  });

  testWidgets('mis citas: programa avisos solo de las citas agendadas (RF13)', (t) async {
    citas = [cita(1, 'agendada'), cita(5, 'agendada'), cita(2, 'completada'), cita(3, 'cancelada')];
    await abrirAgenda(t);
    await t.tap(find.text('Mis citas'));
    await esperar(t);
    expect(rec.citas['paciente'], [1, 5]);
  });

  testWidgets('mis citas: cancelar, calificar y aviso de rechazo', (t) async {
    citas = [
      cita(1, 'agendada'),
      cita(2, 'completada', inicio: '2026-12-01T16:00:00'),
      cita(3, 'cancelada', motivo: 'agenda_llena', inicio: '2026-12-02T16:00:00'),
    ];
    srv.on('POST /citas/1/cancelar', (_) {
      enviados.add(('cancelar', null));
      return {
        'cita': cita(1, 'cancelada'),
        'mensaje': 'Cita cancelada. Si ya la habías pagado, te devolvemos el total.',
      };
    });
    srv.on('POST /citas/2/calificar', (r) {
      enviados.add(('calificar', ServidorFalso.cuerpo(r)));
      return cita(2, 'completada', calificada: true);
    });
    srv.on('PUT /psicologos/7/permisos', (r) {
      enviados.add(('permiso', ServidorFalso.cuerpo(r)));
      return {'animo': true};
    });
    await abrirAgenda(t);
    await t.tap(find.text('Mis citas'));
    await esperar(t);
    expect(find.textContaining('su agenda está llena'), findsOneWidget);
    expect(find.text('Cambiar horario'), findsOneWidget);

    await t.tap(find.text('Compartir ánimo'));
    await esperar(t);
    await t.tap(find.text('Sí, compartir'));
    await esperar(t);
    expect(enviados.last.$1, 'permiso');
    expect(enviados.last.$2, {'animo': true});

    await t.tap(find.text('Calificar'));
    await esperar(t);
    await t.tap(find.byKey(const Key('estrella_4')));
    await t.pump();
    await t.tap(find.text('Enviar'));
    await esperar(t);
    expect(enviados.last.$1, 'calificar');
    expect(enviados.last.$2, {'estrellas': 4});

    await t.tap(find.text('Cancelar').first);
    await esperar(t);
    await t.tap(find.text('Sí, cancelar'));
    await esperar(t);
    expect(enviados.last.$1, 'cancelar');
    expect(find.textContaining('te devolvemos el total'), findsOneWidget);
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
