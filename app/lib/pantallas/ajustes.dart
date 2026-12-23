import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/ajustes.dart';
import '../servicios/sonido.dart';
import '../widgets/comunes.dart';
import '../widgets/rayito.dart';

/// Ajustes y accesibilidad (RNF08): tamaño de letra, alto contraste y menos movimiento.
class AjustesPantalla extends StatelessWidget {
  const AjustesPantalla({super.key});

  @override
  Widget build(BuildContext context) {
    final a = context.watch<Ajustes>();
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: Centrado(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Tamaño de letra', style: texto.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<double>(
              key: const Key('ajuste_texto'),
              showSelectedIcon: false,
              segments: [
                for (final e in Ajustes.tamanosTexto.entries) ButtonSegment(value: e.key, label: Text(e.value)),
              ],
              selected: {a.escalaTexto},
              onSelectionChanged: (s) => a.cambiarEscalaTexto(s.first),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Rayito(tamano: 44, animado: false),
                    const SizedBox(width: 12),
                    Expanded(child: Text('Así se verán los textos de Aurora.', style: texto.bodyLarge)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Colores', style: texto.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              key: const Key('ajuste_tema'),
              showSelectedIcon: false,
              segments: [
                for (final e in Ajustes.temas.entries)
                  ButtonSegment(value: e.key, label: Text(e.value == 'Como el celular' ? 'Auto' : e.value)),
              ],
              selected: {a.tema},
              onSelectionChanged: (s) => a.cambiarTema(s.first),
            ),
            const SizedBox(height: 4),
            Text('"Auto" usa el modo claro u oscuro que tenga tu celular.', style: texto.bodySmall),
            const SizedBox(height: 16),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    key: const Key('ajuste_contraste'),
                    title: const Text('Alto contraste'),
                    subtitle: const Text('Letras más marcadas y bordes en tarjetas y campos.'),
                    value: a.altoContraste,
                    onChanged: a.cambiarAltoContraste,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    key: const Key('ajuste_daltonismo'),
                    title: const Text('Colores para daltonismo'),
                    subtitle: const Text('Colores que se distinguen bien con cualquier tipo de daltonismo.'),
                    value: a.daltonismo,
                    onChanged: a.cambiarDaltonismo,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    key: const Key('ajuste_movimiento'),
                    title: const Text('Menos movimiento'),
                    subtitle: const Text('Rayito y las pantallas se mueven menos.'),
                    value: a.menosMovimiento,
                    onChanged: a.cambiarMenosMovimiento,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text('Sonido', style: texto.titleMedium),
            Card(
              child: Column(
                children: [
                  _Volumen(
                    clave: 'ajuste_musica',
                    icono: Icons.music_note_outlined,
                    titulo: 'Música de fondo',
                    valor: a.volumenMusica,
                    cambiar: a.cambiarVolumenMusica,
                    soltar: (_) => a.guardarVolumenes(),
                  ),
                  const Divider(height: 1),
                  _Volumen(
                    clave: 'ajuste_efectos',
                    icono: Icons.notifications_active_outlined,
                    titulo: 'Efectos',
                    valor: a.volumenEfectos,
                    cambiar: a.cambiarVolumenEfectos,
                    soltar: (_) {
                      a.guardarVolumenes();
                      context.read<Sonido>().efecto('exito'); // para escuchar cómo quedó
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Estos ajustes se guardan solo en este celular. También puedes usar el lector de pantalla y '
              'el tamaño de letra de tu celular: Aurora los respeta. Para que Rayito hable en voz alta, '
              'usa la bocina en el chat.',
              style: texto.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Volumen extends StatelessWidget {
  const _Volumen({
    required this.clave,
    required this.icono,
    required this.titulo,
    required this.valor,
    required this.cambiar,
    required this.soltar,
  });
  final String clave;
  final IconData icono;
  final String titulo;
  final double valor;
  final ValueChanged<double> cambiar;
  final ValueChanged<double> soltar;

  @override
  Widget build(BuildContext context) {
    final pct = (valor * 100).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(valor == 0 ? Icons.volume_off_outlined : icono, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(titulo)),
              Text(valor == 0 ? 'Apagado' : '$pct %'),
              const SizedBox(width: 8),
            ],
          ),
          Slider(
            key: Key(clave),
            value: valor,
            divisions: 10,
            label: valor == 0 ? 'Apagado' : '$pct %',
            semanticFormatterCallback: (v) => v == 0 ? '$titulo apagado' : '$titulo al ${(v * 100).round()} por ciento',
            onChanged: cambiar,
            onChangeEnd: soltar,
          ),
        ],
      ),
    );
  }
}
