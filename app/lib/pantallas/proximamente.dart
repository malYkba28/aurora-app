import 'package:material_ui/material_ui.dart';

import '../widgets/rayito.dart';

/// Pestañas que llegan en otras etapas (agenda con psicólogo, minijuegos).
class ProximamentePantalla extends StatelessWidget {
  const ProximamentePantalla({super.key, required this.titulo, required this.descripcion});
  final String titulo;
  final String descripcion;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Rayito(tamano: 100, animado: false),
            const SizedBox(height: 16),
            Text(titulo, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(descripcion, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text('Próximamente', style: Theme.of(context).textTheme.labelLarge),
          ]),
        ),
      );
}
