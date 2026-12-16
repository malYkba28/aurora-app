import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import '../widgets/comunes.dart';
import 'relajacion/respiracion.dart';
import 'relajacion/sentidos.dart';

void abrirRespiracion(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RespiracionPantalla()));

void abrirSentidos(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SentidosPantalla()));

/// Pestaña Juegos: ejercicios de relajación (siempre disponibles, sin límite) y los minijuegos (etapa 3).
class JuegosPantalla extends StatelessWidget {
  const JuegosPantalla({super.key});

  static const proximos = [
    ('Jardín que crece', Icons.local_florist_outlined),
    ('Mandalas para colorear', Icons.palette_outlined),
    ('Memorama de emociones', Icons.grid_view_rounded),
    ('Burbujas para reventar', Icons.bubble_chart_outlined),
    ('Frasco de gratitud', Icons.favorite_border),
    ('Rompecabezas tranquilos', Icons.extension_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Centrado(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 96),
        children: [
          Text('Para relajarte', style: texto.titleLarge),
          const SizedBox(height: 4),
          const Text('Siempre disponibles, sin límite.'),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const CircleAvatar(backgroundColor: ColoresAurora.sol, child: Icon(Icons.air)),
              title: const Text('Globo de respiración'),
              subtitle: const Text('Respira al ritmo del globo, de 1 a 5 minutos'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => abrirRespiracion(context),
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
          const SizedBox(height: 24),
          Text('Minijuegos', style: texto.titleLarge),
          const SizedBox(height: 4),
          const Text('Muy pronto.'),
          const SizedBox(height: 12),
          for (final j in proximos)
            Card(
              child: ListTile(
                enabled: false,
                leading: Icon(j.$2),
                title: Text(j.$1),
                trailing: const Text('Próximamente'),
              ),
            ),
        ],
      ),
    );
  }
}
