import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../estado/sesion.dart';
import '../widgets/boton_emergencia.dart';
import '../widgets/comunes.dart';

/// Datos y permiso de la madre, padre o tutor (RF02), para cuentas de 16 y 17 años.
/// En el registro es un paso obligatorio; desde Perfil sirve para corregir los datos.
class TutorPantalla extends StatefulWidget {
  const TutorPantalla({super.key, this.editando = false});
  final bool editando;

  @override
  State<TutorPantalla> createState() => _TutorPantallaState();
}

class _TutorPantallaState extends State<TutorPantalla> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _telefono = TextEditingController();
  bool _permiso = false;
  bool _cargando = false;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    if (widget.editando) _leer();
  }

  @override
  void dispose() {
    _nombre.dispose();
    _telefono.dispose();
    super.dispose();
  }

  Future<void> _leer() async {
    try {
      final t = await _s.api.get('/cuenta/tutor') as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _nombre.text = t['nombre'] as String;
        _telefono.text = (t['telefono'] as String?) ?? '';
        _permiso = t['consentimiento_dado'] == true;
      });
    } on ApiError {
      // aún no hay tutor
    }
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _cargando = true);
    try {
      await _s.api.put('/cuenta/tutor', {
        'nombre': _nombre.text.trim(),
        'telefono': _telefono.text.trim(),
        'consentimiento': true,
      });
      if (widget.editando) {
        if (mounted) Navigator.of(context).pop(true);
      } else {
        await _s.refrescar();
      }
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
      appBar: AppBar(title: const Text('Tu madre, padre o tutor')),
      floatingActionButton: widget.editando ? null : const BotonEmergencia(),
      body: SafeArea(
        child: Centrado(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
              children: [
                Text(
                  'Como tienes 16 o 17 años, necesitamos los datos y el permiso de tu madre, padre o tutor. '
                  'Después también verificaremos su INE.',
                  style: texto.bodyLarge,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('tutor_nombre'),
                  controller: _nombre,
                  decoration: const InputDecoration(labelText: 'Nombre completo del tutor'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().length < 3) ? 'Escribe su nombre completo' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('tutor_telefono'),
                  controller: _telefono,
                  decoration: const InputDecoration(labelText: 'Teléfono del tutor'),
                  keyboardType: TextInputType.phone,
                  validator: (v) {
                    final t = (v ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
                    return RegExp(r'^\+?[0-9]{10,15}$').hasMatch(t) ? null : 'Teléfono inválido (10 dígitos)';
                  },
                ),
                const SizedBox(height: 16),
                CheckboxListTile(
                  key: const Key('tutor_permiso'),
                  value: _permiso,
                  onChanged: (v) => setState(() => _permiso = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Mi madre, padre o tutor sabe que uso Aurora y está de acuerdo'),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('tutor_guardar'),
                  onPressed: (_permiso && !_cargando) ? _guardar : null,
                  child: Text(widget.editando ? 'Guardar' : 'Continuar'),
                ),
                if (!widget.editando)
                  TextButton(onPressed: () => _s.cerrarSesion(), child: const Text('Cerrar sesión')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
