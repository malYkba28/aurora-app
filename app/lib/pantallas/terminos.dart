import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../widgets/boton_emergencia.dart';
import '../widgets/comunes.dart';

/// Paso 4 del registro: aceptar términos y aviso de privacidad (RF36).
/// PENDIENTE: los textos legales definitivos (revisión legal).
class TerminosPantalla extends StatefulWidget {
  const TerminosPantalla({super.key});

  @override
  State<TerminosPantalla> createState() => _TerminosPantallaState();
}

class _TerminosPantallaState extends State<TerminosPantalla> {
  bool _terminos = false;
  bool _privacidad = false;
  bool _cargando = false;

  Future<void> _aceptar() async {
    setState(() => _cargando = true);
    final s = context.read<Sesion>();
    try {
      await s.api.post('/cuenta/aceptar-terminos', {'terminos': true, 'privacidad': true});
      await s.refrescar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Antes de empezar')),
      floatingActionButton: const BotonEmergencia(),
      body: SafeArea(
        child: Centrado(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text('Lo más importante', style: texto.titleLarge),
              const SizedBox(height: 12),
              const _Punto('Aurora es un acompañamiento: no sustituye a un psicólogo, a un médico ni a un servicio de emergencias.'),
              const _Punto('Rayito no da diagnósticos ni recomienda medicamentos.'),
              const _Punto('Si Rayito detecta que estás en peligro, la app puede avisar a un psicólogo o a servicios de emergencia.'),
              const _Punto('Tus conversaciones y notas se guardan cifradas. Puedes borrar tu cuenta y todos tus datos cuando quieras.'),
              const SizedBox(height: 8),
              Text('Los textos completos de los términos y del aviso de privacidad están en revisión.',
                  style: texto.bodySmall),
              const SizedBox(height: 16),
              CheckboxListTile(
                key: const Key('terminos'),
                value: _terminos,
                onChanged: (v) => setState(() => _terminos = v ?? false),
                title: const Text('Acepto los términos y condiciones'),
                controlAffinity: ListTileControlAffinity.leading,
              ),
              CheckboxListTile(
                key: const Key('privacidad'),
                value: _privacidad,
                onChanged: (v) => setState(() => _privacidad = v ?? false),
                title: const Text('Acepto el aviso de privacidad'),
                controlAffinity: ListTileControlAffinity.leading,
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('terminos_continuar'),
                onPressed: (_terminos && _privacidad && !_cargando) ? _aceptar : null,
                child: const Text('Continuar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Punto extends StatelessWidget {
  const _Punto(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(padding: EdgeInsets.only(top: 3), child: Icon(Icons.check_circle_outline, size: 18)),
            const SizedBox(width: 8),
            Expanded(child: Text(texto)),
          ],
        ),
      );
}
