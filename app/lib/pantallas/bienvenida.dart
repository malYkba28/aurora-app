import 'package:material_ui/material_ui.dart';

import '../widgets/comunes.dart';
import '../widgets/rayito.dart';
import 'login.dart';
import 'registro.dart';

class BienvenidaPantalla extends StatelessWidget {
  const BienvenidaPantalla({super.key});

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Centrado(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                const Rayito(tamano: 160),
                const SizedBox(height: 16),
                Text('Aurora', style: texto.displaySmall?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text('Hola, soy Rayito. Estoy aquí para escucharte.',
                    style: texto.titleMedium, textAlign: TextAlign.center),
                const Spacer(),
                FilledButton(
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RegistroPantalla())),
                  child: const Text('Crear cuenta'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginPantalla())),
                  child: const Text('Ya tengo cuenta'),
                ),
                const SizedBox(height: 16),
                Text('Aurora no sustituye la atención de un profesional de la salud mental.',
                    style: texto.bodySmall, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
