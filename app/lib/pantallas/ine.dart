import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../widgets/boton_emergencia.dart';
import '../widgets/comunes.dart';

/// Paso 3 del registro: verificación de INE (RF02, RF24).
/// PENDIENTE: conectar el proveedor de verificación. En desarrollo el backend puede usar REQUERIR_INE=false.
class InePantalla extends StatelessWidget {
  const InePantalla({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Sesion>();
    final menor = s.usuario?['es_menor'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Verificar identidad')),
      floatingActionButton: const BotonEmergencia(),
      body: SafeArea(
        child: Centrado(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.badge_outlined, size: 72),
                const SizedBox(height: 16),
                Text(
                  menor
                      ? 'Necesitamos verificar la INE de tu madre, padre o tutor.'
                      : 'Necesitamos verificar tu INE.',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                const Text(
                  'La verificación estará disponible muy pronto. Solo guardamos el resultado, nunca la foto de la credencial.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                OutlinedButton(onPressed: () => s.refrescar(), child: const Text('Revisar de nuevo')),
                TextButton(onPressed: () => s.cerrarSesion(), child: const Text('Cerrar sesión')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
