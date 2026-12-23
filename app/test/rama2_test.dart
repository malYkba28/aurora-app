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
  late AlmacenEnMemoria almacen;
  late Sesion sesion;
  late LanzadorFalso lanzador;
  late List<Map<String, dynamic>> enviados;

  setUp(() {
    srv = ServidorFalso();
    almacen = AlmacenEnMemoria()
      ..datos['access_token'] = 'A'
      ..datos['refresh_token'] = 'R';
    lanzador = LanzadorFalso();
    enviados = [];
    sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
    srv.on('GET /auth/yo', (_) => usuario);
    srv.on('GET /cuenta/estado', (_) => estado('listo'));
    srv.on('GET /emergencia/datos-sin-conexion', (_) => {'linea_crisis': linea, 'contactos': [], 'texto_sms': 'x'});
    srv.on('GET /animo/resumen', (_) => {'dias': 7, 'registros': 0, 'promedio': null, 'ultimo': null});
    srv.on('GET /chat/conversaciones', (_) => []);
    srv.on('GET /cuenta/uso', (_) => {'mensajes_enviados': 0, 'mensajes_restantes': 20, 'minutos_juego': 0});
    srv.on('GET /avatar', (_) => {'tipo_base': 'animal', 'configuracion': {'color': '#B8A9E0'}});
    srv.on('GET /animo', (_) => [
          {'id': 1, 'valor': 4, 'etiqueta': 'bien', 'nota': 'Buen día', 'creado_en': '2026-12-15T15:00:00'}
        ]);
  });

  Future<void> abrir(WidgetTester t) async {
    t.view.physicalSize = const Size(1200, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await sesion.iniciar();
    await t.pumpWidget(AuroraApp(sesion: sesion, lanzador: lanzador, ubicador: const UbicadorFalso(), recordatorios: RecordatoriosFalsos(disponible: false)));
    await esperar(t);
  }

  testWidgets('registrar ánimo bajo ofrece platicar con Rayito', (t) async {
    srv.on('POST /animo', (r) {
      enviados.add(ServidorFalso.cuerpo(r));
      return {'id': 9, 'valor': 2, 'etiqueta': 'mal', 'nota': 'cansado', 'creado_en': '2026-12-15T18:00:00'};
    });
    await abrir(t);
    expect(find.text('¿Cómo te sientes hoy?'), findsOneWidget);
    await t.tap(find.byKey(const Key('carita_2')));
    await esperar(t);
    await t.enterText(find.byKey(const Key('animo_nota')), '  cansado ');
    await t.tap(find.text('Guardar'));
    await esperar(t);
    expect(enviados, [
      {'valor': 2, 'nota': 'cansado'}
    ]);
    expect(find.text('¡Gracias por contarme!'), findsOneWidget);
    await t.tap(find.text('Sí, platicar'));
    await esperar(t);
    expect(find.textContaining('Cuéntame lo que quieras'), findsOneWidget);
  });

  testWidgets('registrar ánimo sin nota no manda el campo y cancelar no manda nada', (t) async {
    srv.on('POST /animo', (r) {
      enviados.add(ServidorFalso.cuerpo(r));
      return {'id': 9, 'valor': 5, 'etiqueta': 'muy bien', 'nota': null, 'creado_en': '2026-12-15T18:00:00'};
    });
    await abrir(t);
    await t.tap(find.byKey(const Key('carita_5')));
    await esperar(t);
    await t.tap(find.text('Cancelar'));
    await esperar(t);
    expect(enviados, isEmpty);
    await t.tap(find.byKey(const Key('carita_5')));
    await esperar(t);
    await t.tap(find.text('Guardar'));
    await esperar(t);
    expect(enviados, [
      {'valor': 5}
    ]);
    expect(find.text('Sí, platicar'), findsNothing); // solo se ofrece con ánimo bajo
  });

  Future<void> irAlChat(WidgetTester t) async {
    await t.tap(find.text('Chat'));
    await esperar(t);
  }

  Map<String, dynamic> respuesta(String nivel, Map<String, dynamic> acciones, {int restantes = 19}) => {
        'mensaje_usuario': {'id': 50, 'emisor': 'usuario', 'texto': 'hola', 'creado_en': '2026-12-15T18:00:00'},
        'respuesta': {'id': 51, 'emisor': 'rayito', 'texto': 'Aquí estoy contigo.', 'creado_en': '2026-12-15T18:00:01'},
        'nivel_riesgo': nivel,
        'tipo_riesgo': 'ninguno',
        'acciones': acciones,
        'mensajes_restantes_hoy': restantes,
      };

  testWidgets('chat: conversación normal crea la conversación y muestra la respuesta', (t) async {
    srv.on('POST /chat/conversaciones', (_) => {'id': 3, 'iniciada_en': '2026-12-15T18:00:00'});
    srv.on('POST /chat/conversaciones/3/mensajes', (r) {
      enviados.add(ServidorFalso.cuerpo(r));
      return respuesta('sin_riesgo', {}, restantes: 19);
    });
    await abrir(t);
    await irAlChat(t);
    expect(find.text('Quedan 20'), findsOneWidget);
    await t.enterText(find.byKey(const Key('chat_entrada')), 'Hola Rayito');
    await t.tap(find.byKey(const Key('chat_enviar')));
    await esperar(t);
    expect(enviados, [
      {'texto': 'Hola Rayito'}
    ]);
    expect(find.text('Hola Rayito'), findsOneWidget);
    expect(find.text('Aquí estoy contigo.'), findsOneWidget);
    expect(find.text('Quedan 19'), findsOneWidget);
    expect(find.byKey(const Key('chat_ayuda')), findsNothing);
  });

  testWidgets('chat: riesgo moderado muestra la línea de crisis y pregunta si avisar al psicólogo', (t) async {
    srv.on('POST /chat/conversaciones', (_) => {'id': 3, 'iniciada_en': '2026-12-15T18:00:00'});
    srv.on('POST /chat/conversaciones/3/mensajes', (_) => respuesta('moderado', {
          'mostrar_linea_crisis': true,
          'linea_crisis': linea,
          'sugerir_cita': true,
          'preguntar_aviso_psicologo': true,
        }));
    srv.on('POST /chat/mensajes/50/aviso', (r) {
      enviados.add(ServidorFalso.cuerpo(r));
      return {'alerta_id': 8, 'mensaje': 'Gracias por confiar.'};
    });
    await abrir(t);
    await irAlChat(t);
    await t.enterText(find.byKey(const Key('chat_entrada')), 'me siento muy mal');
    await t.tap(find.byKey(const Key('chat_enviar')));
    await esperar(t);
    expect(find.text('¿Quieres que avisemos a un psicólogo para que te contacte?'), findsOneWidget);
    await t.tap(find.text('Sí, avisar'));
    await esperar(t);
    expect(enviados, [
      {'acepta': true}
    ]);
    expect(find.byKey(const Key('chat_ayuda')), findsOneWidget);
    await t.tap(find.text('Llamar a Línea de la Vida'));
    expect(lanzador.llamadas, ['8009112000']);
  });

  testWidgets('chat: riesgo muy alto muestra el botón para pedir ayuda', (t) async {
    srv.on('GET /chat/conversaciones', (_) => [
          {'id': 3, 'iniciada_en': '2026-12-15T17:00:00'}
        ]);
    srv.on('GET /chat/conversaciones/3/mensajes', (_) => [
          {'id': 1, 'emisor': 'rayito', 'texto': 'Mensaje anterior', 'creado_en': '2026-12-15T17:00:00'}
        ]);
    srv.on('POST /chat/conversaciones/3/mensajes', (_) => respuesta('muy_alto', {
          'mostrar_linea_crisis': true,
          'linea_crisis': linea,
          'sugerir_cita': true,
          'mostrar_boton_emergencia': true,
          'alerta_id': 4,
        }));
    await abrir(t);
    await irAlChat(t);
    expect(find.text('Mensaje anterior'), findsOneWidget); // retoma la última conversación
    await t.enterText(find.byKey(const Key('chat_entrada')), 'ya no quiero seguir');
    await t.tap(find.byKey(const Key('chat_enviar')));
    await esperar(t);
    expect(find.text('Tu seguridad es lo más importante'), findsOneWidget);
    await t.tap(find.text('Pedir ayuda ahora'));
    await esperar(t);
    expect(find.text('¿Necesitas ayuda ahora?'), findsOneWidget);
  });

  testWidgets('chat: límite diario y Rayito no disponible se muestran claramente', (t) async {
    srv.on('POST /chat/conversaciones', (_) => {'id': 3, 'iniciada_en': '2026-12-15T18:00:00'});
    srv.on('POST /chat/conversaciones/3/mensajes',
        (_) => ServidorFalso.error(429, 'Llegaste al límite de 20 mensajes de hoy.'));
    await abrir(t);
    await irAlChat(t);
    await t.enterText(find.byKey(const Key('chat_entrada')), 'hola');
    await t.tap(find.byKey(const Key('chat_enviar')));
    await esperar(t);
    expect(find.text('Llegaste al límite de 20 mensajes de hoy.'), findsOneWidget);
    expect(find.text('No se envió'), findsOneWidget);
    expect(find.text('Quedan 0'), findsOneWidget);
  });

  testWidgets('perfil: muestra el historial y agrega un contacto validando el teléfono', (t) async {
    final contactos = <Map<String, dynamic>>[];
    srv.on('GET /contactos', (_) => contactos);
    srv.on('POST /contactos', (r) {
      final c = ServidorFalso.cuerpo(r);
      enviados.add(c);
      contactos.add({'id': 1, 'parentesco': null, ...c});
      return contactos.last;
    });
    await abrir(t);
    await t.tap(find.text('Perfil'));
    await esperar(t);
    expect(find.text('Kevin Bernal'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Buen día'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Buen día'), findsOneWidget);
    await t.ensureVisible(find.text('Contactos de confianza'));
    await t.pump();
    await t.tap(find.text('Contactos de confianza'));
    await esperar(t);
    expect(find.text('Todavía no tienes contactos de confianza.'), findsOneWidget);
    expect(find.text('Ayuda'), findsOneWidget); // el botón de emergencia sigue visible
    await t.tap(find.byKey(const Key('contacto_agregar')));
    await esperar(t);
    await t.enterText(find.byKey(const Key('contacto_nombre')), 'Diana');
    await t.enterText(find.byKey(const Key('contacto_telefono')), '123');
    await t.tap(find.byKey(const Key('contacto_guardar')));
    await t.pump();
    expect(find.text('Teléfono inválido (10 dígitos)'), findsOneWidget);
    await t.enterText(find.byKey(const Key('contacto_telefono')), '327 105 0000');
    await t.enterText(find.byKey(const Key('contacto_parentesco')), 'Novia');
    await t.tap(find.byKey(const Key('contacto_guardar')));
    await esperar(t);
    expect(enviados, [
      {'nombre': 'Diana', 'telefono': '327 105 0000', 'parentesco': 'Novia'}
    ]);
    expect(find.text('Diana'), findsOneWidget);
    // se actualizan los datos para el botón sin internet
    expect(srv.llamadas.where((l) => l == 'GET /emergencia/datos-sin-conexion').length, greaterThanOrEqualTo(2));
  });

  testWidgets('perfil: borrar cuenta pide escribir BORRAR y regresa a la bienvenida', (t) async {
    srv.on('DELETE /cuenta', (r) {
      enviados.add(ServidorFalso.cuerpo(r));
      return ServidorFalso.vacio();
    });
    await abrir(t);
    await t.tap(find.text('Perfil'));
    await esperar(t);
    await t.drag(find.text('Mi ánimo'), const Offset(0, -1500)); // baja hasta el final del perfil
    await esperar(t);
    await t.tap(find.byKey(const Key('borrar_cuenta')));
    await esperar(t);
    await t.enterText(find.byKey(const Key('borrar_contrasena')), 'segura123');
    await t.enterText(find.byKey(const Key('borrar_confirmacion')), 'borrar');
    await t.pump();
    await t.tap(find.byKey(const Key('borrar_confirmar')));
    await esperar(t);
    expect(enviados, isEmpty); // en minúsculas no cuenta
    await t.enterText(find.byKey(const Key('borrar_confirmacion')), 'BORRAR');
    await t.pump();
    await t.tap(find.byKey(const Key('borrar_confirmar')));
    await esperar(t);
    expect(enviados, [
      {'contrasena': 'segura123', 'confirmacion': 'BORRAR'}
    ]);
    expect(find.text('Crear cuenta'), findsOneWidget);
    expect(almacen.datos, isEmpty);
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
