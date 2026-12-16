import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../widgets/comunes.dart';

/// Formulario del perfil profesional: sirve para la solicitud (RF03) y para editar el perfil.
class SolicitudPsicologoPantalla extends StatefulWidget {
  const SolicitudPsicologoPantalla({super.key, this.perfil});
  final Map<String, dynamic>? perfil; // null = solicitud nueva

  @override
  State<SolicitudPsicologoPantalla> createState() => _SolicitudPsicologoPantallaState();
}

class _SolicitudPsicologoPantallaState extends State<SolicitudPsicologoPantalla> {
  final _form = GlobalKey<FormState>();
  late final _cedula = TextEditingController(text: widget.perfil?['cedula'] as String?);
  late final _precio = TextEditingController(
    text: widget.perfil == null ? '' : (widget.perfil!['precio_mxn'] as num).toStringAsFixed(0),
  );
  late final _descripcion = TextEditingController(text: widget.perfil?['descripcion'] as String?);
  late final _direccion = TextEditingController(text: widget.perfil?['direccion_consultorio'] as String?);
  late final _municipio = TextEditingController(text: widget.perfil?['municipio'] as String? ?? 'Tepic');
  late String? _especialidad = widget.perfil?['especialidad'] as String?;
  late String _modalidad = widget.perfil?['modalidad'] as String? ?? 'videollamada';
  late int _duracion = widget.perfil?['duracion_cita_min'] as int? ?? 50;
  List<String> _especialidades = [];
  bool _enviando = false;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _s.api.get('/psicologos/especialidades').then((e) {
      if (mounted) setState(() => _especialidades = (e as List).cast<String>());
    }, onError: (_) {});
  }

  @override
  void dispose() {
    for (final c in [_cedula, _precio, _descripcion, _direccion, _municipio]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _enviando = true);
    final datos = {
      'cedula': _cedula.text.trim(),
      'especialidad': _especialidad,
      'descripcion': _descripcion.text.trim(),
      'precio_mxn': double.parse(_precio.text.trim()),
      'modalidad': _modalidad,
      'direccion_consultorio': _modalidad == 'videollamada' ? null : _direccion.text.trim(),
      'municipio': _municipio.text.trim(),
      'duracion_cita_min': _duracion,
    };
    try {
      if (widget.perfil == null) {
        await _s.api.post('/psicologos/solicitud', datos);
      } else {
        await _s.api.put('/psicologos/yo', datos);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nueva = widget.perfil == null;
    return Scaffold(
      appBar: AppBar(title: Text(nueva ? 'Soy psicólogo' : 'Mi perfil profesional')),
      body: SafeArea(
        child: Centrado(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              children: [
                if (nueva)
                  const Text(
                    'Revisaremos tu cédula profesional antes de que aparezcas en el directorio. '
                    'Te avisaremos cuando tu perfil esté aprobado.',
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('psi_cedula'),
                  controller: _cedula,
                  enabled: nueva || widget.perfil!['estado'] != 'aprobado',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Cédula profesional'),
                  validator: (v) => RegExp(r'^[0-9]{7,8}$').hasMatch((v ?? '').trim()) ? null : 'Son 7 u 8 números',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('psi_especialidad'),
                  initialValue: _especialidad,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Especialidad'),
                  items: [for (final e in _especialidades) DropdownMenuItem(value: e, child: Text(e))],
                  onChanged: (v) => setState(() => _especialidad = v),
                  validator: (v) => v == null ? 'Elige tu especialidad' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('psi_descripcion'),
                  controller: _descripcion,
                  maxLines: 4,
                  maxLength: 2000,
                  decoration: const InputDecoration(labelText: 'Sobre ti y tu forma de trabajar'),
                ),
                TextFormField(
                  key: const Key('psi_precio'),
                  controller: _precio,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Precio por cita (MXN)', prefixText: '\$ '),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null || n < 0 || n > 10000) ? 'Escribe un precio válido' : null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _duracion,
                  decoration: const InputDecoration(labelText: 'Duración de cada cita'),
                  items: [
                    for (final m in const [30, 45, 50, 60, 90]) DropdownMenuItem(value: m, child: Text('$m minutos')),
                  ],
                  onChanged: (v) => setState(() => _duracion = v ?? 50),
                ),
                const SizedBox(height: 16),
                const Text('¿Cómo das tus citas?'),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'presencial', label: Text('Presencial')),
                    ButtonSegment(value: 'videollamada', label: Text('Video')),
                    ButtonSegment(value: 'ambas', label: Text('Ambas')),
                  ],
                  selected: {_modalidad},
                  onSelectionChanged: (s) => setState(() => _modalidad = s.first),
                ),
                if (_modalidad != 'videollamada') ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('psi_direccion'),
                    controller: _direccion,
                    decoration: const InputDecoration(labelText: 'Dirección del consultorio'),
                    validator: (v) => (v ?? '').trim().length < 5 ? 'Escribe la dirección del consultorio' : null,
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _municipio,
                  decoration: const InputDecoration(labelText: 'Municipio'),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('psi_enviar'),
                  onPressed: _enviando ? null : _enviar,
                  child: Text(nueva ? 'Enviar solicitud' : 'Guardar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
