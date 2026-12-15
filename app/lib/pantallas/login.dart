import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../widgets/comunes.dart';

class LoginPantalla extends StatefulWidget {
  const LoginPantalla({super.key});

  @override
  State<LoginPantalla> createState() => _LoginPantallaState();
}

class _LoginPantallaState extends State<LoginPantalla> {
  final _form = GlobalKey<FormState>();
  final _usuario = TextEditingController();
  final _contrasena = TextEditingController();
  bool _cargando = false;
  bool _ver = false;

  @override
  void dispose() {
    _usuario.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _cargando = true);
    try {
      await context.read<Sesion>().login(_usuario.text, _contrasena.text);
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
    return Scaffold(
      appBar: AppBar(title: const Text('Iniciar sesión')),
      body: SafeArea(
        child: Centrado(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                TextFormField(
                  key: const Key('login_usuario'),
                  controller: _usuario,
                  decoration: const InputDecoration(labelText: 'Correo o teléfono'),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Escribe tu correo o teléfono' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('login_contrasena'),
                  controller: _contrasena,
                  obscureText: !_ver,
                  decoration: InputDecoration(
                    labelText: 'Contraseña',
                    suffixIcon: IconButton(
                      tooltip: _ver ? 'Ocultar' : 'Mostrar',
                      icon: Icon(_ver ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _ver = !_ver),
                    ),
                  ),
                  autofillHints: const [AutofillHints.password],
                  validator: (v) => (v == null || v.isEmpty) ? 'Escribe tu contraseña' : null,
                  onFieldSubmitted: (_) => _entrar(),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('login_entrar'),
                  onPressed: _cargando ? null : _entrar,
                  child: Text(_cargando ? 'Entrando…' : 'Entrar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
