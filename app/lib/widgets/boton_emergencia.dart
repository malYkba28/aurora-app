import 'package:material_ui/material_ui.dart';

import '../pantallas/emergencia.dart';
import '../tema.dart';

/// Botón de emergencia: aparece en todas las pantallas después de iniciar sesión (RF14).
class BotonEmergencia extends StatelessWidget {
  const BotonEmergencia({super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      heroTag: 'emergencia',
      backgroundColor: ColoresAurora.emergencia,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.sos_rounded),
      label: const Text('Ayuda'),
      tooltip: 'Botón de emergencia',
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const EmergenciaPantalla(), fullscreenDialog: true),
      ),
    );
  }
}
