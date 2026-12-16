import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:aurora/widgets/ubicador.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

void main() {
  late ServidorFalso srv;
  late AlmacenEnMemoria almacen;
  late Sesion sesion;
  late LanzadorFalso lanzador;
  var paso = 'listo';
  Ubicacion? ubicacionFalsa;

  setUp(() {
    srv = ServidorFalso();
    almacen = AlmacenEnMemoria();
    lanzador = LanzadorFalso();
    sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
    paso = 'listo';
    ubicacionFalsa = null;
    srv.on('GET /auth/yo', (_) => usuario);
    srv.on('GET /cuenta/estado', (_) => estado(paso));
    srv.on('GET /emergencia/datos-sin-conexion', (_) => {
          'linea_crisis': linea,
          'contactos': [
            {'id': 1, 'nombre': 'Diana', 'telefono': '3270000000'}
          ],
          'texto_sms': 'Kevin necesita apoyo. Ubicación: {ubicacion}',
        });
  });

  Future<void> abrir(WidgetTester t) async {
    // pantalla tipo celular alto para que todo quepa sin desplazarse
    t.view.physicalSize = const Size(1200, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await sesion.iniciar();
    await t.pumpWidget(AuroraApp(sesion: sesion, lanzador: lanzador, ubicador: UbicadorFalso(ubicacionFalsa), recordatorios: RecordatoriosFalsos(disponible: false)));
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> esperar(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('sin sesión muestra la bienvenida', (t) async {
    await abrir(t);
    expect(find.text('Crear cuenta'), findsOneWidget);
    expect(find.text('Ya tengo cuenta'), findsOneWidget);
  });

  testWidgets('login correcto lleva a aceptar los términos', (t) async {
    paso = 'aceptar_terminos';
    srv.on('POST /auth/login', (r) {
      final c = ServidorFalso.cuerpo(r);
      if (c['usuario'] == 'k@x.mx' && c['contrasena'] == 'segura123') {
        return {'access_token': 'A', 'refresh_token': 'R', 'token_type': 'bearer'};
      }
      return ServidorFalso.error(401, 'Correo o contraseña incorrectos');
    });
    srv.on('POST /cuenta/aceptar-terminos', (_) {
      paso = 'listo';
      return {'ok': true};
    });
    await abrir(t);
    await t.tap(find.text('Ya tengo cuenta'));
    await esperar(t);

    await t.enterText(find.byKey(const Key('login_usuario')), 'k@x.mx');
    await t.enterText(find.byKey(const Key('login_contrasena')), 'mala');
    await t.tap(find.byKey(const Key('login_entrar')));
    await esperar(t);
    expect(find.text('Correo o contraseña incorrectos'), findsOneWidget);

    await t.enterText(find.byKey(const Key('login_contrasena')), 'segura123');
    await t.tap(find.byKey(const Key('login_entrar')));
    await esperar(t);
    expect(find.text('Antes de empezar'), findsOneWidget);

    // no deja continuar sin marcar las dos casillas
    await t.tap(find.byKey(const Key('terminos_continuar')));
    await esperar(t);
    expect(srv.llamadas, isNot(contains('POST /cuenta/aceptar-terminos')));
    await t.tap(find.byKey(const Key('terminos')));
    await t.tap(find.byKey(const Key('privacidad')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('terminos_continuar')));
    await t.pump();
    await t.tap(find.byKey(const Key('terminos_continuar')));
    await esperar(t);
    expect(find.text('Inicio'), findsOneWidget); // barra de pestañas
    expect(find.text('¡Hola, Kevin!'), findsOneWidget);
  });

  testWidgets('registro valida los datos antes de mandarlos', (t) async {
    await abrir(t);
    await t.tap(find.text('Crear cuenta'));
    await esperar(t);
    await t.enterText(find.byKey(const Key('reg_nombre')), 'K');
    await t.enterText(find.byKey(const Key('reg_contrasena')), 'corta');
    await t.ensureVisible(find.byKey(const Key('reg_crear')));
    await t.tap(find.byKey(const Key('reg_crear')));
    await t.pump();
    expect(find.text('Escribe tu nombre'), findsOneWidget);
    expect(find.text('Escribe un correo o un teléfono'), findsOneWidget);
    expect(find.text('Mínimo 8 caracteres'), findsOneWidget);
    expect(srv.llamadas, isNot(contains('POST /auth/registro')));
  });

  testWidgets('cuestionario: la de agudeza aparece si hay riesgo y un resultado agudo lleva a apoyo', (t) async {
    almacen.datos..['access_token'] = 'A'..['refresh_token'] = 'R';
    paso = 'cuestionario';
    Map<String, dynamic> p(int id, String tipo, {bool riesgo = false, bool agudeza = false}) => {
          'id': id,
          'orden': id,
          'texto': 'Pregunta $id',
          'tipo_respuesta': tipo,
          'opciones': tipo == 'si_no' ? ['No', 'Sí'] : ['Nunca', 'Varios días', 'Más de la mitad', 'Casi diario'],
          'es_tamizaje_riesgo': riesgo,
          'solo_si_hay_riesgo': agudeza,
        };
    srv.on('GET /cuestionarios/inicial', (_) => [
          {
            'codigo': 'PHQ9_ASQ',
            'nombre': 'PHQ',
            'preguntas': [p(1, 'escala'), p(2, 'si_no', riesgo: true), p(3, 'si_no', agudeza: true)],
          },
          {
            'codigo': 'GAD7',
            'nombre': 'GAD',
            'preguntas': [p(4, 'escala')],
          },
        ]);
    Map<String, dynamic>? enviado;
    srv.on('POST /cuestionarios/PHQ9_ASQ/respuestas', (r) {
      enviado = ServidorFalso.cuerpo(r);
      return {
        'aplicacion_id': 7,
        'siguiente': 'emergencia',
        'acciones': {'mostrar_linea_crisis': true, 'linea_crisis': linea, 'alerta_id': 3},
      };
    });
    await abrir(t);
    expect(find.text('Pregunta 1'), findsOneWidget);
    expect(find.text('Pregunta 1 de 2'), findsOneWidget);
    expect(find.textContaining('puntaje'), findsNothing);

    await t.tap(find.byKey(const Key('opcion_0')));
    await t.pump();
    await t.tap(find.byKey(const Key('opcion_1'))); // "Sí" en la de riesgo
    await t.pump();
    expect(find.text('Pregunta 3'), findsOneWidget); // aparece la de agudeza
    expect(find.text('Pregunta 3 de 3'), findsOneWidget);
    await t.tap(find.byKey(const Key('opcion_1')));
    await esperar(t);

    expect(enviado!['respuestas'], [
      {'pregunta_id': 1, 'valor': 0},
      {'pregunta_id': 2, 'valor': 1},
      {'pregunta_id': 3, 'valor': 1},
    ]);
    expect(find.text('Estamos contigo'), findsOneWidget);
    expect(find.textContaining('Línea de la Vida'), findsOneWidget);

    await t.tap(find.text('Continuar'));
    await esperar(t);
    expect(find.text('Pregunta 4'), findsOneWidget); // sigue con el GAD-7
  });

  testWidgets('botón de emergencia sin internet: llama y manda SMS con los datos guardados', (t) async {
    almacen.datos..['access_token'] = 'A'..['refresh_token'] = 'R';
    ubicacionFalsa = tepic;
    await abrir(t);
    await esperar(t); // el contenedor guarda los datos de emergencia
    expect(almacen.datos[Sesion.kDatosEmergencia], isNotNull);

    srv.sinConexion = true;
    await t.tap(find.text('Ayuda'));
    await esperar(t);
    expect(find.text('¿Necesitas ayuda ahora?'), findsOneWidget);
    await t.tap(find.text('Sí, llamar ahora'));
    await esperar(t);
    expect(lanzador.llamadas, ['8009112000']);
    expect(find.text('¿Avisamos a tus contactos de confianza?'), findsOneWidget);
    expect(find.textContaining('No hay conexión'), findsOneWidget);

    await t.tap(find.text('Sí, avisarles'));
    await esperar(t);
    expect(lanzador.mensajes, ['3270000000|Kevin necesita apoyo. Ubicación: https://maps.google.com/?q=21.504167,-104.894722']);
    expect(find.text('Aquí estamos contigo.'), findsOneWidget);
    // la sesión sigue abierta aunque no haya internet
    expect(almacen.datos['refresh_token'], 'R');
  });

  testWidgets('botón de emergencia con internet registra la alerta y respeta el "no"', (t) async {
    almacen.datos..['access_token'] = 'A'..['refresh_token'] = 'R';
    Map<String, dynamic>? confirmacion;
    Map<String, dynamic>? aviso;
    srv.on('POST /emergencia', (r) {
      confirmacion = ServidorFalso.cuerpo(r);
      return {
        'alerta_id': 5,
        'linea_crisis': linea,
        'contactos': [
          {'id': 1, 'nombre': 'Diana', 'telefono': '3270000000'}
        ],
        'preguntar_aviso_contactos': true,
      };
    });
    srv.on('POST /emergencia/5/contactos', (r) {
      aviso = ServidorFalso.cuerpo(r);
      return {'avisados': 0, 'mensaje': 'ok'};
    });
    await abrir(t);
    await esperar(t);
    await t.tap(find.text('Ayuda'));
    await esperar(t);
    // cancelar no manda nada
    await t.tap(find.text('Cancelar'));
    await esperar(t);
    expect(srv.llamadas, isNot(contains('POST /emergencia')));

    await t.tap(find.text('Ayuda'));
    await esperar(t);
    await t.tap(find.text('Sí, llamar ahora'));
    await esperar(t);
    expect(confirmacion, {'confirmado': true}); // sin permiso de ubicación, la alerta sale igual
    expect(lanzador.llamadas, ['8009112000']);
    await t.tap(find.text('No por ahora'));
    await esperar(t);
    expect(aviso, {'acepta': false});
    expect(lanzador.mensajes, isEmpty);
  });

  testWidgets('botón de emergencia manda la ubicación con la alerta', (t) async {
    almacen.datos..['access_token'] = 'A'..['refresh_token'] = 'R';
    ubicacionFalsa = tepic;
    Map<String, dynamic>? confirmacion;
    srv.on('POST /emergencia', (r) {
      confirmacion = ServidorFalso.cuerpo(r);
      return {'alerta_id': 5, 'linea_crisis': linea, 'contactos': [], 'preguntar_aviso_contactos': false};
    });
    await abrir(t);
    await esperar(t);
    await t.tap(find.text('Ayuda'));
    await esperar(t);
    await t.tap(find.text('Sí, llamar ahora'));
    await esperar(t);
    expect(confirmacion, {
      'confirmado': true,
      'ubicacion': {'latitud': 21.504167, 'longitud': -104.894722, 'precision_metros': 12.0},
    });
    expect(find.text('Aquí estamos contigo.'), findsOneWidget);
  });
}
