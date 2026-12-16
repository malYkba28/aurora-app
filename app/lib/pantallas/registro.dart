import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../widgets/comunes.dart';

class RegistroPantalla extends StatefulWidget {
  const RegistroPantalla({super.key});

  @override
  State<RegistroPantalla> createState() => _RegistroPantallaState();
}

class _RegistroPantallaState extends State<RegistroPantalla> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _correo = TextEditingController();
  final _telefono = TextEditingController();
  final _contrasena = TextEditingController();
  DateTime? _nacimiento;
  bool _cargando = false;

  static const edadMinima = 16;

  @override
  void dispose() {
    for (final c in [_nombre, _correo, _telefono, _contrasena]) {
      c.dispose();
    }
    super.dispose();
  }

  static int edad(DateTime nac, DateTime hoy) {
    var e = hoy.year - nac.year;
    if (hoy.month < nac.month || (hoy.month == nac.month && hoy.day < nac.day)) e--;
    return e;
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.now();
    final f = await showDatePicker(
      context: context,
      initialDate: _nacimiento ?? DateTime(hoy.year - 18, hoy.month, 1),
      firstDate: DateTime(hoy.year - 100),
      lastDate: hoy,
      helpText: 'Fecha de nacimiento',
    );
    if (f != null) setState(() => _nacimiento = f);
  }

  Future<void> _crear() async {
    if (!_form.currentState!.validate()) return;
    if (_nacimiento == null) {
      mostrarError(context, 'Elige tu fecha de nacimiento');
      return;
    }
    setState(() => _cargando = true);
    try {
      await context.read<Sesion>().registrar(
            nombre: _nombre.text,
            correo: _correo.text,
            telefono: _telefono.text,
            contrasena: _contrasena.text,
            nacimiento: _nacimiento!,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _nacimiento;
    final menor = f != null && edad(f, DateTime.now()) < 18 && edad(f, DateTime.now()) >= edadMinima;
    final muyJoven = f != null && edad(f, DateTime.now()) < edadMinima;
    return Scaffold(
      appBar: AppBar(title: const Text('Crear cuenta')),
      body: SafeArea(
        child: Centrado(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                TextFormField(
                  key: const Key('reg_nombre'),
                  controller: _nombre,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().length < 2) ? 'Escribe tu nombre' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('reg_correo'),
                  controller: _correo,
                  decoration: const InputDecoration(labelText: 'Correo'),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    final c = (v ?? '').trim();
                    if (c.isEmpty && _telefono.text.trim().isEmpty) return 'Escribe un correo o un teléfono';
                    if (c.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(c)) {
                      return 'Correo inválido';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('reg_telefono'),
                  controller: _telefono,
                  decoration: const InputDecoration(labelText: 'Teléfono (opcional si pusiste correo)'),
                  keyboardType: TextInputType.phone,
                  validator: (v) {
                    final t = (v ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
                    if (t.isNotEmpty && !RegExp(r'^\+?[0-9]{10,15}$').hasMatch(t)) return 'Teléfono inválido';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('reg_contrasena'),
                  controller: _contrasena,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Contraseña',
                    helperText: 'Mínimo 8 caracteres, con al menos una letra y un número',
                  ),
                  validator: (v) {
                    final c = v ?? '';
                    if (c.length < 8) return 'Mínimo 8 caracteres';
                    if (!RegExp(r'[A-Za-z]').hasMatch(c) || !RegExp(r'[0-9]').hasMatch(c)) {
                      return 'Usa al menos una letra y un número';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const Key('reg_fecha'),
                  onPressed: _elegirFecha,
                  icon: const Icon(Icons.cake_outlined),
                  label: Text(f == null
                      ? 'Fecha de nacimiento'
                      : '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}'),
                ),
                if (muyJoven)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('Aurora es para personas de $edadMinima años o más.',
                        style: TextStyle(color: Colors.red)),
                  ),
                if (menor)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('Como tienes 16 o 17 años, necesitarás el permiso y la INE de tu madre, padre o tutor.'),
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('reg_crear'),
                  onPressed: (_cargando || muyJoven) ? null : _crear,
                  child: Text(_cargando ? 'Creando cuenta…' : 'Crear cuenta'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
