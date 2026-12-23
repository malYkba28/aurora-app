import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'juegos/logros_tienda.dart';
import 'juegos/minijuegos.dart';
import 'juegos/registro_partida.dart';
import 'relajacion/respiracion.dart';
import 'relajacion/sentidos.dart';

/// El globo de respiración da Soles pero no cuenta para el límite de juego (RF46).
void abrirRespiracion(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => const RegistroPartida(juego: 'respiracion', minimoSegundos: 30, child: RespiracionPantalla()),
  ),
);

void abrirSentidos(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SentidosPantalla()));

/// Pestaña Juegos: ejercicios de relajación (sin límite), minijuegos (30 min al día), Soles, logros y tienda.
class JuegosPantalla extends StatefulWidget {
  const JuegosPantalla({super.key});

  @override
  State<JuegosPantalla> createState() => _JuegosPantallaState();
}

class _JuegosPantallaState extends State<JuegosPantalla> {
  Map<String, dynamic>? _estado;
  Map<String, dynamic>? _evento;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final api = context.read<Sesion>().api;
      final e = await api.get('/juegos/estado') as Map<String, dynamic>;
      if (mounted) setState(() => _estado = e);
      final ev = await api.get('/eventos/actual') as Map<String, dynamic>?;
      if (mounted) setState(() => _evento = ev);
    } catch (_) {
      // sin conexión: se puede jugar igual, solo no se ven los Soles
    }
  }

  Future<void> _abrir(Widget pantalla, {bool cuentaTiempo = true}) async {
    if (cuentaTiempo && (_estado?['minutos_restantes'] as int? ?? 1) <= 0) {
      mostrarError(context, 'Ya jugaste tus 30 minutos de hoy. El globo de respiración sigue disponible.');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => pantalla));
    await Future<void>.delayed(const Duration(milliseconds: 400)); // deja que se registre la partida
    await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final e = _estado;
    final restantes = e?['minutos_restantes'] as int?;
    final juegos = <(String, String, IconData, Widget Function())>[
      (
        'jardin',
        'Ve crecer tu jardín',
        Icons.local_florist_outlined,
        () => JardinPantalla(nivel: e?['nivel_jardin'] as int? ?? 0),
      ),
      ('mandalas', 'Colorea con calma', Icons.palette_outlined, () => const MandalasPantalla()),
      ('memorama', 'Encuentra las emociones', Icons.grid_view_rounded, () => const MemoramaPantalla()),
      ('burbujas', 'Revienta burbujas', Icons.bubble_chart_outlined, () => const BurbujasPantalla()),
      ('gratitud', 'Guarda lo que agradeces', Icons.favorite_border, () => const GratitudPantalla()),
      ('rompecabezas', 'Ordena las fichas', Icons.extension_outlined, () => const RompecabezasPantalla()),
    ];
    const nombres = {
      'jardin': 'Jardín que crece',
      'mandalas': 'Mandalas para colorear',
      'memorama': 'Memorama de emociones',
      'burbujas': 'Burbujas para reventar',
      'gratitud': 'Frasco de gratitud',
      'rompecabezas': 'Rompecabezas tranquilos',
    };
    return RefreshIndicator(
      onRefresh: _cargar,
      child: Centrado(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Card(
              color: ColoresAurora.sol.withValues(alpha: 0.3),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.wb_sunny, color: ColoresAurora.durazno, size: 32),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e == null ? 'Soles' : '${e['soles']} Soles',
                            key: const Key('juegos_soles'),
                            style: texto.titleLarge,
                          ),
                          if (restantes != null) Text('Te quedan $restantes min de juego hoy', style: texto.bodySmall),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Logros',
                      onPressed: () => _abrir(const LogrosPantalla(), cuentaTiempo: false),
                      icon: const Icon(Icons.emoji_events_outlined),
                    ),
                    IconButton(
                      tooltip: 'Tienda',
                      onPressed: () => _abrir(const TiendaPantalla(), cuentaTiempo: false),
                      icon: const Icon(Icons.storefront_outlined),
                    ),
                  ],
                ),
              ),
            ),
            if (_evento != null) ...[
              const SizedBox(height: 8),
              BannerEvento(
                evento: _evento!,
                alTocar: () => _abrir(const TiendaPantalla(), cuentaTiempo: false),
              ),
            ],
            const SizedBox(height: 16),
            Text('Para relajarte', style: texto.titleLarge),
            const Text('Siempre disponibles, sin límite.'),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const CircleAvatar(backgroundColor: ColoresAurora.sol, child: Icon(Icons.air)),
                title: const Text('Globo de respiración'),
                subtitle: const Text('Respira al ritmo del globo, de 1 a 5 minutos'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  abrirRespiracion(context);
                },
              ),
            ),
            Card(
              child: ListTile(
                leading: const CircleAvatar(backgroundColor: ColoresAurora.lavanda, child: Icon(Icons.spa_outlined)),
                title: const Text('5, 4, 3, 2, 1'),
                subtitle: const Text('Vuelve al presente usando tus sentidos'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => abrirSentidos(context),
              ),
            ),
            const SizedBox(height: 16),
            Text('Minijuegos', style: texto.titleLarge),
            const Text('Tranquilos y sin prisa. Ganas Soles mientras juegas.'),
            const SizedBox(height: 8),
            for (final j in juegos)
              Card(
                child: ListTile(
                  leading: Icon(j.$3),
                  title: Text(nombres[j.$1]!),
                  subtitle: Text(j.$2),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _abrir(j.$4()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
