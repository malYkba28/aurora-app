import 'dart:math' as math;

import 'package:aurora/api/almacen_tokens.dart';
import 'package:aurora/api/api.dart';
import 'package:aurora/estado/sesion.dart';
import 'package:aurora/servicios/sonido.dart';
import 'package:aurora/main.dart';
import 'package:aurora/pantallas/juegos/minijuegos.dart';
import 'package:aurora/pantallas/juegos/registro_partida.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'arnes.dart';
import 'servidor_falso.dart';

Map<String, dynamic> estadoJuegos({int soles = 12, int restantes = 30, List logros = const []}) => {
  'soles': soles,
  'minutos_usados': 30 - restantes,
  'minutos_restantes': restantes,
  'limite_minutos': 30,
  'juegos': {},
  'nivel_jardin': 4,
  'logros_nuevos': logros,
};

void main() {
  group('lógica', () {
    test('el rompecabezas mezclado siempre se puede resolver y no empieza resuelto', () {
      for (var s = 0; s < 20; s++) {
        final f = mezclarRompecabezas(3, math.Random(s));
        expect(f.toSet(), {0, 1, 2, 3, 4, 5, 6, 7, 8});
        // paridad de inversiones (con el hueco abajo a la derecha tras un número par de pasos) = solución alcanzable
        final sin = f.where((x) => x != 0).toList();
        var inv = 0;
        for (var i = 0; i < sin.length; i++) {
          for (var j = i + 1; j < sin.length; j++) {
            if (sin[i] > sin[j]) inv++;
          }
        }
        expect(inv.isEven, isTrue);
      }
      expect(resuelto([1, 2, 3, 4, 5, 6, 7, 8, 0]), isTrue);
      expect(vecinosDe(4, 3)..sort(), [1, 3, 5, 7]);
      expect(vecinosDe(0, 3)..sort(), [1, 3]);
    });

    test('el mandala sabe qué parte tocaste', () {
      expect(parteEn(const Offset(0, 0), 100), (0, 0));
      expect(parteEn(const Offset(95, 1), 100), (4, 0));
      expect(parteEn(const Offset(0, 50), 100)!.$1, 2);
      expect(parteEn(const Offset(200, 0), 100), isNull);
    });
  });

  group('en la app', () {
    late ServidorFalso srv;
    late Sesion sesion;
    late List<(String, Map<String, dynamic>)> enviados;
    var restantes = 30;

    setUp(() {
      srv = ServidorFalso();
      enviados = [];
      restantes = 30;
      final almacen = AlmacenEnMemoria()
        ..datos['access_token'] = 'A'
        ..datos['refresh_token'] = 'R';
      sesion = Sesion(Api(baseUrl: 'http://x', almacen: almacen, cliente: srv.cliente));
      srv.on('GET /auth/yo', (_) => usuario);
      srv.on('GET /cuenta/estado', (_) => estado('listo'));
      srv.on('GET /juegos/estado', (_) => estadoJuegos(restantes: restantes));
      srv.on('POST /juegos/partidas', (r) {
        enviados.add(('partida', ServidorFalso.cuerpo(r)));
        return {
          ...estadoJuegos(
            logros: [
              {
                'codigo': 'primera_partida',
                'nombre': 'A jugar',
                'descripcion': '',
                'premio_soles': 5,
                'premio_cosmetico': null,
                'obtenido': true,
                'obtenido_en': null,
              },
            ],
          ),
          'soles_ganados': 2,
          'mensaje': '¡Ganaste 2 Soles!',
        };
      });
    });

    Future<void> abrirJuegos(WidgetTester t) async {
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
      await t.tap(find.text('Juegos'));
      await esperar(t);
    }

    Future<void> tocarJuego(WidgetTester t, String nombre) async {
      await t.drag(find.text('Para relajarte'), const Offset(0, -600)); // la lista de juegos está más abajo
      await esperar(t);
      await t.tap(find.text(nombre));
      await esperar(t);
    }

    testWidgets('muestra Soles y minutos, y al salir de un juego registra la partida', (t) async {
      await abrirJuegos(t);
      expect(find.text('12 Soles'), findsOneWidget);
      expect(find.text('Te quedan 30 min de juego hoy'), findsOneWidget);
      await tocarJuego(t, 'Rompecabezas tranquilos');
      final inicio = DateTime.now();
      relojPartidas = () => inicio.add(const Duration(seconds: 15)); // jugó 15 segundos
      addTearDown(() => relojPartidas = DateTime.now);
      await t.pageBack();
      await esperar(t);
      expect(enviados.single.$2['juego'], 'rompecabezas');
      expect(enviados.single.$2['segundos'], greaterThanOrEqualTo(10));
      expect(find.textContaining('¡Ganaste 2 Soles!'), findsOneWidget);
      expect(find.textContaining('Nuevo logro: A jugar'), findsOneWidget);
    });

    testWidgets('si sale enseguida no cuenta la partida', (t) async {
      await abrirJuegos(t);
      await tocarJuego(t, 'Burbujas para reventar');
      await t.pageBack();
      await esperar(t);
      expect(enviados, isEmpty);
    });

    testWidgets('sin minutos no abre minijuegos, pero sí la respiración', (t) async {
      restantes = 0;
      await abrirJuegos(t);
      await tocarJuego(t, 'Memorama de emociones');
      expect(find.textContaining('Ya jugaste tus 30 minutos'), findsOneWidget);
      expect(find.byKey(const Key('carta_0')), findsNothing);
      await t.drag(find.text('Minijuegos'), const Offset(0, 600));
      await esperar(t);
      await t.tap(find.text('Globo de respiración'));
      await esperar(t);
      expect(find.byKey(const Key('respiracion_boton')), findsOneWidget);
    });

    testWidgets('evento de temporada: aviso en Juegos y accesorio en la tienda', (t) async {
      const evento = {
        'codigo': 'fin_de_ano',
        'nombre': 'Fiestas de fin de año',
        'mensaje': 'Aquí estamos contigo.',
        'termina': '2027-01-06',
        'accesorio': 'gorro_festivo',
        'accesorio_nombre': 'Gorro festivo',
      };
      srv.on('GET /eventos/actual', (_) => evento);
      srv.on('GET /avatar', (_) => {'tipo_base': 'animal', 'configuracion': {}});
      srv.on('GET /tienda', (_) => {
        'soles': 10,
        'evento': evento,
        'cosmeticos': [
          {
            'codigo': 'gorro_festivo',
            'nombre': 'Gorro festivo',
            'slot': 'cabeza',
            'precio_soles': 40,
            'tengo': false,
            'equipado': false,
            'evento': 'Fiestas de fin de año',
            'disponible_hasta': '2027-01-06',
          },
        ],
      });
      await abrirJuegos(t);
      expect(find.text('Fiestas de fin de año'), findsOneWidget);
      expect(find.text('Gorro festivo en la tienda hasta el 6 de enero.'), findsOneWidget);
      await t.tap(find.byKey(const Key('banner_evento')));
      await esperar(t);
      expect(find.text('Tienda'), findsOneWidget);
      expect(find.textContaining('De temporada · hasta el 6 de enero'), findsOneWidget);
    });

    testWidgets('sin evento no hay aviso', (t) async {
      srv.on('GET /eventos/actual', (_) => null);
      await abrirJuegos(t);
      expect(find.byKey(const Key('banner_evento')), findsNothing);
      expect(find.byKey(const Key('juegos_soles')), findsOneWidget);
    });

    testWidgets('tienda: comprar y ponerse un accesorio', (t) async {
      var tengo = false, puesto = false, soles = 40;
      Map<String, dynamic> tienda() => {
        'soles': soles,
        'cosmeticos': [
          {
            'codigo': 'mono',
            'nombre': 'Moño',
            'slot': 'cuello',
            'precio_soles': 20,
            'tengo': tengo,
            'equipado': puesto,
          },
          {
            'codigo': 'halo_rayito',
            'nombre': 'Halo de Rayito',
            'slot': 'cabeza',
            'precio_soles': null,
            'tengo': false,
            'equipado': false,
          },
        ],
      };
      srv.on('GET /tienda', (_) => tienda());
      srv.on('GET /avatar', (_) => {'tipo_base': 'animal', 'configuracion': {}});
      srv.on('POST /tienda/mono/comprar', (_) {
        tengo = true;
        soles -= 20;
        return tienda();
      });
      srv.on('PUT /tienda/equipar', (r) {
        enviados.add(('equipar', ServidorFalso.cuerpo(r)));
        puesto = true;
        return tienda();
      });
      await abrirJuegos(t);
      await t.tap(find.byTooltip('Tienda'));
      await esperar(t);
      expect(find.text('Por logro'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('20 Soles'));
      await esperar(t);
      expect(find.bySemanticsLabel('20 Soles'), findsOneWidget);
      await t.tap(find.text('Ponerme'));
      await esperar(t);
      expect(enviados.last.$2, {
        'cosmeticos': ['mono'],
      });
      expect(find.text('Quitar'), findsOneWidget);
      expect(find.bySemanticsLabel('mono'), findsOneWidget); // se ve en el avatar
    });
  });

  group('minijuegos', () {
    late SonidoFalso sonido;
    Future<void> solo(WidgetTester t, Widget w) async {
      sonido = SonidoFalso();
      t.view.physicalSize = const Size(1200, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final srv = ServidorFalso()..on('POST /juegos/partidas', (_) => {});
      final sesion = Sesion(Api(baseUrl: 'http://x', almacen: AlmacenEnMemoria(), cliente: srv.cliente));
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: sesion),
            Provider<Sonido>.value(value: sonido),
          ],
          child: MaterialApp(home: w),
        ),
      );
    }

    testWidgets('memorama: encontrar una pareja la deja visible', (t) async {
      await solo(t, const MemoramaPantalla(semilla: 1));
      final cartas = List.generate(12, (i) => find.byKey(Key('carta_$i')));
      // busca la pareja de la carta 0 volteando de dos en dos
      await t.tap(cartas[0]);
      await t.pump();
      final nombre0 = t
          .widget<Semantics>(find.descendant(of: cartas[0], matching: find.byType(Semantics)).first)
          .properties
          .label;
      var pareja = -1;
      for (var i = 1; i < 12 && pareja < 0; i++) {
        await t.tap(cartas[i]);
        await t.pump();
        final n = t
            .widget<Semantics>(find.descendant(of: cartas[i], matching: find.byType(Semantics)).first)
            .properties
            .label;
        if (n == nombre0) {
          pareja = i;
        } else {
          await t.pump(const Duration(seconds: 1));
          await t.tap(cartas[0]);
          await t.pump();
        }
      }
      expect(sonido.efectos, ['pareja']);
      await t.pump(const Duration(seconds: 1));
      expect(
        t.widget<Semantics>(find.descendant(of: cartas[0], matching: find.byType(Semantics)).first).properties.label,
        nombre0,
      );
      expect(
        t
            .widget<Semantics>(find.descendant(of: cartas[pareja], matching: find.byType(Semantics)).first)
            .properties
            .label,
        nombre0,
      );
    });

    testWidgets('burbujas: reventar una suma', (t) async {
      await solo(t, const BurbujasPantalla(semilla: 3));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('burbuja')), findsWidgets);
      await t.tap(find.byKey(const Key('burbuja')).first, warnIfMissed: false);
      await t.pump();
      expect(find.text('Reventaste 1'), findsOneWidget);
      expect(sonido.efectos, ['burbuja']);
      expect(sonido.musicas, [true]); // música de fondo mientras juega
    });

    testWidgets('frasco de gratitud: guardar', (t) async {
      final lista = <Map<String, dynamic>>[];
      t.view.physicalSize = const Size(1200, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final srv = ServidorFalso()
        ..on('GET /gratitud', (_) => lista)
        ..on('POST /gratitud', (r) {
          lista.insert(0, {'id': 1, 'texto': ServidorFalso.cuerpo(r)['texto'], 'fecha': '2026-12-17T20:00:00'});
          return lista.first;
        });
      final sesion = Sesion(Api(baseUrl: 'http://x', almacen: AlmacenEnMemoria(), cliente: srv.cliente));
      sonido = SonidoFalso();
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: sesion),
            Provider<Sonido>.value(value: sonido),
          ],
          child: const MaterialApp(home: GratitudPantalla()),
        ),
      );
      await esperar(t);
      expect(find.text('Tu frasco tiene 0 cosas'), findsOneWidget);
      await t.enterText(find.byKey(const Key('gratitud_texto')), 'Mi familia');
      await t.tap(find.byKey(const Key('gratitud_guardar')));
      await esperar(t);
      expect(find.text('Mi familia'), findsOneWidget);
      expect(find.text('Tu frasco tiene 1 cosa'), findsOneWidget);
      expect(sonido.efectos, ['exito']);
    });

    testWidgets('jardín muestra el nivel', (t) async {
      await solo(t, const JardinPantalla(nivel: 4));
      expect(find.text('Nivel 4 de 10'), findsOneWidget);
    });
  });
}

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}
