import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

void main() {
  testWidgets('mis datos: muestra el resumen y copia todo', (t) async {
    final srv = ServidorFalso();
    final almacen = AlmacenEnMemoria()
      ..datos['access_token'] = 'A'
      ..datos['refresh_token'] = 'R';
    final sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
    srv.on('GET /auth/yo', (_) => usuario);
    srv.on('GET /cuenta/estado', (_) => estado('listo'));
    srv.on('GET /avatar', (_) => {'tipo_base': 'animal', 'configuracion': {}});
    srv.on('GET /animo', (_) => []);
    srv.on(
      'GET /cuenta/mis-datos',
      (_) => {
        'cuenta': {'nombre': 'Kevin'},
        'animo': [
          {'valor': 4},
          {'valor': 3},
        ],
        'gratitud': [],
        'perfil_de_psicologo': null,
      },
    );
    String? copiado;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map)['text'] as String;
      return null;
    });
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
        voz: VozFalsa(),
      ),
    );
    await esperar(t);
    await t.tap(find.text('Perfil'));
    await esperar(t);
    await t.ensureVisible(find.text('Mis datos'));
    await t.tap(find.text('Mis datos'));
    await esperar(t);
    await t.tap(find.byKey(const Key('mis_datos_preparar')));
    await esperar(t);
    expect(find.text('Registros de ánimo'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Nada guardado'), findsNWidgets(2));
    await t.tap(find.byKey(const Key('mis_datos_copiar')));
    await esperar(t);
    expect(copiado, contains('"nombre": "Kevin"'));
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
