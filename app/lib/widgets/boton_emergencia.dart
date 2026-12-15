import 'package:material_ui/material_ui.dart';

import '../pantallas/emergencia.dart';
import '../tema.dart';

/// Botón de emergencia: aparece en todas las pantallas después de iniciar sesión (RF14).
class BotonEmergencia extends StatelessWidget {
  const BotonEmergencia({super.key, this.compacto = false});

  /// Versión chica para encabezados (por ejemplo, el del chat).
  final bool compacto;

  void _abrir(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const EmergenciaPantalla(), fullscreenDialog: true),
      );

  @override
  Widget build(BuildContext context) {
    if (compacto) {
      return FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: ColoresAurora.emergencia,
          foregroundColor: Colors.white,
          visualDensity: VisualDensity.compact,
          minimumSize: const Size(0, 36), // el tema usa botones de ancho completo
        ),
        onPressed: () => _abrir(context),
        icon: const Icon(Icons.sos_rounded, semanticLabel: 'Botón de emergencia'),
        label: const Text('Ayuda'),
      );
    }
    return FloatingActionButton.extended(
      heroTag: 'emergencia',
      backgroundColor: ColoresAurora.emergencia,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.sos_rounded),
      label: const Text('Ayuda'),
      tooltip: 'Botón de emergencia',
      onPressed: () => _abrir(context),
    );
  }
}
