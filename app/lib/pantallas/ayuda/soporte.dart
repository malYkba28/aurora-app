import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../util/fechas.dart';
import '../../widgets/comunes.dart';

const temasSoporte = {
  'cuenta': 'Mi cuenta',
  'citas': 'Citas',
  'pagos': 'Pagos',
  'app': 'La app falla',
  'seguridad': 'Seguridad o privacidad',
  'otro': 'Otro',
};

/// Ayuda y soporte (RF47): preguntas frecuentes y mensajes al equipo de Aurora.
class AyudaPantalla extends StatefulWidget {
  const AyudaPantalla({super.key});

  @override
  State<AyudaPantalla> createState() => _AyudaPantallaState();
}

class _AyudaPantallaState extends State<AyudaPantalla> {
  List<Map<String, dynamic>>? _preguntas;
  List<Map<String, dynamic>> _mios = [];
  String _tema = 'app';
  final _texto = TextEditingController();
  bool _enviando = false;
  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final p = await _s.api.get('/ayuda/preguntas') as List;
      final m = await _s.api.get('/soporte') as List;
      if (mounted) {
        setState(() {
          _preguntas = p.cast<Map<String, dynamic>>();
          _mios = m.cast<Map<String, dynamic>>();
        });
      }
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _enviar() async {
    final t = _texto.text.trim();
    if (t.length < 5) {
      avisar(context, 'Cuéntanos un poco más (mínimo 5 letras).');
      return;
    }
    setState(() => _enviando = true);
    try {
      final r = await _s.api.post('/soporte', {'tema': _tema, 'mensaje': t}) as Map<String, dynamic>;
      _texto.clear();
      if (!mounted) return;
      setState(() => _mios = [r, ..._mios]);
      avisar(context, 'Mensaje enviado. Te avisaremos cuando respondamos.');
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preguntas;
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Ayuda y soporte')),
      body: p == null
          ? const Center(child: CircularProgressIndicator())
          : Centrado(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('Preguntas frecuentes', style: texto.titleMedium),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        for (final q in p)
                          ExpansionTile(
                            title: Text(q['pregunta'] as String),
                            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            expandedAlignment: Alignment.centerLeft,
                            children: [Text(q['respuesta'] as String)],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Escríbenos', style: texto.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Este canal no es para emergencias. Si estás en peligro, usa el botón de Ayuda.',
                    style: texto.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: const Key('soporte_tema'),
                    isExpanded: true,
                    initialValue: _tema,
                    decoration: const InputDecoration(labelText: 'Tema'),
                    items: [for (final e in temasSoporte.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: (v) => setState(() => _tema = v ?? 'otro'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('soporte_mensaje'),
                    controller: _texto,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(labelText: '¿En qué te ayudamos?'),
                  ),
                  FilledButton(
                    key: const Key('soporte_enviar'),
                    onPressed: _enviando ? null : _enviar,
                    child: const Text('Enviar'),
                  ),
                  if (_mios.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text('Mis mensajes', style: texto.titleMedium),
                    const SizedBox(height: 8),
                    for (final m in _mios) _MensajeSoporte(m),
                  ],
                ],
              ),
            ),
    );
  }
}

class _MensajeSoporte extends StatelessWidget {
  const _MensajeSoporte(this.m);
  final Map<String, dynamic> m;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final respuesta = m['respuesta'] as String?;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${temasSoporte[m['tema']] ?? m['tema']} · ${fechaCorta(fechaLocal(m['fecha'] as String))}',
              style: texto.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(m['mensaje'] as String),
            const SizedBox(height: 8),
            if (respuesta == null)
              Text('Esperando respuesta', style: texto.bodySmall?.copyWith(fontStyle: FontStyle.italic))
            else ...[
              Text('Respuesta de Aurora', style: texto.labelLarge),
              Text(respuesta),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pestaña del admin: mensajes de soporte sin responder.
class AdminSoporte extends StatefulWidget {
  const AdminSoporte({super.key});

  @override
  State<AdminSoporte> createState() => _AdminSoporteState();
}

class _AdminSoporteState extends State<AdminSoporte> {
  List<Map<String, dynamic>>? _lista;
  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = await _s.api.get('/admin/soporte') as List;
      if (mounted) setState(() => _lista = l.cast<Map<String, dynamic>>());
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _responder(Map<String, dynamic> m) async {
    final texto = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoRespuesta(para: m['usuario'] as String),
    );
    if (texto == null || texto.length < 2) return;
    try {
      await _s.api.post('/admin/soporte/${m['id']}/respuesta', {'respuesta': texto});
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _lista;
    final texto = Theme.of(context).textTheme;
    if (l == null) return const Center(child: CircularProgressIndicator());
    if (l.isEmpty) {
      return const Center(child: Text('No hay mensajes de soporte pendientes.'));
    }
    return Centrado(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final m in l)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${m['usuario']}${m['correo'] == null ? '' : ' · ${m['correo']}'}', style: texto.titleSmall),
                    Text(
                      '${temasSoporte[m['tema']] ?? m['tema']} · ${fechaCorta(fechaLocal(m['fecha'] as String))}',
                      style: texto.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    Text(m['mensaje'] as String),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(onPressed: () => _responder(m), child: const Text('Responder')),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DialogoRespuesta extends StatefulWidget {
  const _DialogoRespuesta({required this.para});
  final String para;

  @override
  State<_DialogoRespuesta> createState() => _DialogoRespuestaState();
}

class _DialogoRespuestaState extends State<_DialogoRespuesta> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Responder a ${widget.para}'),
    content: TextField(
      key: const Key('soporte_respuesta'),
      controller: _ctrl,
      maxLines: 4,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Respuesta'),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      TextButton(onPressed: () => Navigator.pop(context, _ctrl.text.trim()), child: const Text('Enviar')),
    ],
  );
}
