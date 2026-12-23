import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../tema.dart';
import '../widgets/caritas.dart';
import '../widgets/comunes.dart';
import '../widgets/rayito.dart';
import 'juegos.dart';
import 'mensajes/notificaciones.dart';

/// Inicio: saludo de Rayito, registro de ánimo con caritas (RF05) y acceso al chat.
class InicioPantalla extends StatefulWidget {
  const InicioPantalla({super.key, this.irAlChat});
  final VoidCallback? irAlChat;

  @override
  State<InicioPantalla> createState() => _InicioPantallaState();
}

class _InicioPantallaState extends State<InicioPantalla> {
  Map<String, dynamic>? _resumen;
  int? _hoy; // carita registrada en esta visita
  bool _guardando = false;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final r = await _s.api.get('/animo/resumen?dias=7') as Map<String, dynamic>;
      if (mounted) setState(() => _resumen = r);
    } catch (_) {
      // sin conexión: la pantalla sigue funcionando
    }
  }

  Future<void> _registrar(int valor) async {
    final nota = await _pedirNota(valor);
    if (nota == null) return; // canceló
    setState(() => _guardando = true);
    try {
      await _s.api.post('/animo', {'valor': valor, if (nota.trim().isNotEmpty) 'nota': nota.trim()});
      if (!mounted) return;
      setState(() => _hoy = valor);
      await _cargar();
      if (!mounted) return;
      if (valor <= 2) await _ofrecerChat();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  /// Devuelve la nota ('' si no escribió nada) o null si canceló.
  Future<String?> _pedirNota(int valor) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(children: [Carita(valor, tamano: 32), const SizedBox(width: 8), Text(caritas[valor]!.$2)]),
        content: TextField(
          key: const Key('animo_nota'),
          controller: c,
          maxLength: 1000,
          maxLines: 3,
          decoration: const InputDecoration(labelText: '¿Quieres contar algo más? (opcional)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Guardar')),
        ],
      ),
    );
  }

  Future<void> _ofrecerChat() async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text('Siento que hoy no te sientas bien. ¿Quieres platicar con Rayito?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ahora no')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sí, platicar')),
        ],
      ),
    );
    if (si == true) widget.irAlChat?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Sesion>();
    final texto = Theme.of(context).textTheme;
    final promedio = (_resumen?['promedio'] as num?)?.toDouble();
    final registros = _resumen?['registros'] as int? ?? 0;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: Centrado(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
          children: [
            const Align(alignment: Alignment.topRight, child: CampanaNotificaciones()),
            const Center(child: Rayito(tamano: 130)),
            const SizedBox(height: 8),
            Text('¡Hola, ${s.nombreCorto}!', style: texto.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Text(_hoy == null ? '¿Cómo te sientes hoy?' : '¡Gracias por contarme!',
                      style: texto.titleMedium),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final v in caritas.keys)
                        Semantics(
                          button: true,
                          selected: _hoy == v,
                          label: caritas[v]!.$2,
                          excludeSemantics: true,
                          child: InkResponse(
                            key: Key('carita_$v'),
                            onTap: _guardando ? null : () => _registrar(v),
                            radius: 28,
                            child: AnimatedScale(
                              scale: _hoy == v ? 1.25 : 1,
                              duration: const Duration(milliseconds: 200),
                              child: Carita(v, tamano: 44),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (registros > 0 && promedio != null) ...[
                    const SizedBox(height: 12),
                    Text('Esta semana registraste tu ánimo $registros ${registros == 1 ? 'vez' : 'veces'}.',
                        style: texto.bodySmall),
                  ],
                ]),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: widget.irAlChat,
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('Platicar con Rayito'),
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                key: const Key('ejercicio_dia'),
                leading: const CircleAvatar(backgroundColor: ColoresAurora.sol, child: Icon(Icons.air)),
                title: const Text('Ejercicio del día'),
                subtitle: const Text('Un minuto de respiración con el globo'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => abrirRespiracion(context),
              ),
            ),
            const SizedBox(height: 24),
            Text('Recuerda: Aurora te acompaña, pero no sustituye a un profesional.',
                style: texto.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75)),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
