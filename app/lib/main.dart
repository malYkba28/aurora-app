import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'api/almacen_tokens.dart';
import 'api/api.dart';
import 'config.dart';
import 'estado/ajustes.dart';
import 'estado/sesion.dart';
import 'pantallas/avatar.dart';
import 'pantallas/bienvenida.dart';
import 'pantallas/contenedor.dart';
import 'pantallas/cuestionario.dart';
import 'pantallas/ine.dart';
import 'pantallas/terminos.dart';
import 'pantallas/tutor.dart';
import 'tema.dart';
import 'widgets/lanzador.dart';
import 'widgets/ubicador.dart';
import 'servicios/recordatorios.dart';
import 'servicios/sonido.dart';
import 'servicios/voz.dart';
import 'widgets/rayito.dart';

void main() {
  final sesion = Sesion(Api(baseUrl: apiUrl, almacen: AlmacenSeguro()))..iniciar();
  runApp(AuroraApp(sesion: sesion));
}

class AuroraApp extends StatelessWidget {
  const AuroraApp({
    super.key,
    required this.sesion,
    this.lanzador = const Lanzador(),
    this.ubicador = const Ubicador(),
    this.recordatorios,
    this.voz,
    this.ajustes,
    this.sonido,
  });
  final Sesion sesion;
  final Lanzador lanzador;
  final Ubicador ubicador;
  final Recordatorios? recordatorios;
  final Voz? voz;
  final Ajustes? ajustes;
  final Sonido? sonido;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: sesion),
        Provider.value(value: lanzador),
        Provider.value(value: ubicador),
        Provider<Recordatorios>(create: (_) => recordatorios ?? RecordatoriosLocales()),
        Provider<Voz>(create: (_) => voz ?? VozDelCelular(sesion.api.almacen)),
        ChangeNotifierProvider<Ajustes>(create: (_) => (ajustes ?? Ajustes(sesion.api.almacen))..cargar()),
        ProxyProvider<Ajustes, Sonido>(update: (_, a, previo) => previo ?? sonido ?? SonidoReal(a)),
      ],
      child: Consumer<Ajustes>(
        builder: (_, a, _) => MaterialApp(
          title: 'Aurora',
          debugShowCheckedModeBanner: false,
          theme: temaAurora(altoContraste: a.altoContraste),
          darkTheme: temaAurora(altoContraste: a.altoContraste, oscuro: true),
          themeMode: switch (a.tema) {
            'oscuro' => ThemeMode.dark,
            'sistema' => ThemeMode.system,
            _ => ThemeMode.light,
          },
          // Tamaño de letra y menos movimiento (RNF08), encima de lo que ya pida el sistema.
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(mq.textScaler.scale(1) * a.escalaTexto),
                disableAnimations: mq.disableAnimations || a.menosMovimiento,
              ),
              child: child!,
            );
          },
          home: const Raiz(),
        ),
      ),
    );
  }
}

/// Decide qué pantalla mostrar según la sesión y el paso del registro que falta.
class Raiz extends StatelessWidget {
  const Raiz({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Sesion>();
    final Widget pantalla = switch (s.estado) {
      EstadoSesion.cargando => const Scaffold(body: Center(child: Rayito(tamano: 120))),
      EstadoSesion.sinSesion => const BienvenidaPantalla(),
      EstadoSesion.conSesion => switch (s.siguientePaso) {
          'datos_tutor' => const TutorPantalla(),
          'verificar_ine' => const InePantalla(),
          'aceptar_terminos' => const TerminosPantalla(),
          'cuestionario' => const CuestionarioPantalla(),
          'crear_avatar' => const AvatarPantalla(),
          _ => const ContenedorPantalla(),
        },
    };
    // Sin animación entre pasos: dos Scaffold a la vez duplicarían los avisos (SnackBar) en pantalla.
    return KeyedSubtree(key: ValueKey('${s.estado}-${s.siguientePaso}'), child: pantalla);
  }
}
