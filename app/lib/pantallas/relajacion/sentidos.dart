import 'package:material_ui/material_ui.dart';

import '../../widgets/boton_emergencia.dart';
import '../../widgets/rayito.dart';

/// Ejercicio 5-4-3-2-1 para volver al presente usando los sentidos.
/// PENDIENTE: el psicólogo del equipo valida los textos (RF08).
const pasosSentidos = [
  (5, 'cosas que puedes ver', Icons.visibility_outlined),
  (4, 'cosas que puedes tocar', Icons.back_hand_outlined),
  (3, 'sonidos que puedes escuchar', Icons.hearing_outlined),
  (2, 'olores que puedes notar', Icons.air),
  (1, 'sabor que puedes sentir', Icons.restaurant_outlined),
];

class SentidosPantalla extends StatefulWidget {
  const SentidosPantalla({super.key});

  @override
  State<SentidosPantalla> createState() => _SentidosPantallaState();
}

class _SentidosPantallaState extends State<SentidosPantalla> {
  int _paso = 0;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final fin = _paso >= pasosSentidos.length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('5, 4, 3, 2, 1'),
        actions: const [Padding(padding: EdgeInsets.only(right: 8), child: BotonEmergencia(compacto: true))],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Rayito(tamano: 100),
              const SizedBox(height: 16),
              if (fin) ...[
                Text('¡Lo lograste!', style: texto.headlineSmall),
                const SizedBox(height: 8),
                const Text('Tómate un momento para notar cómo te sientes ahora.', textAlign: TextAlign.center),
              ] else ...[
                LinearProgressIndicator(value: _paso / pasosSentidos.length),
                const SizedBox(height: 24),
                Icon(pasosSentidos[_paso].$3, size: 56),
                const SizedBox(height: 12),
                Text('Nombra ${pasosSentidos[_paso].$1} ${pasosSentidos[_paso].$2}',
                    key: const Key('sentidos_paso'), style: texto.titleLarge, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                const Text('Puedes decirlas en voz alta o solo pensarlas. Ve sin prisa.', textAlign: TextAlign.center),
              ],
              const SizedBox(height: 32),
              FilledButton(
                key: const Key('sentidos_siguiente'),
                onPressed: () => fin ? Navigator.of(context).pop() : setState(() => _paso++),
                child: Text(fin ? 'Terminar' : 'Listo, siguiente'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
