import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../widgets/boton_emergencia.dart';
import '../widgets/comunes.dart';

const maxContactos = 5;

/// Contactos de confianza (RF13): hasta 5. Se avisan desde el botón de emergencia.
class ContactosPantalla extends StatefulWidget {
  const ContactosPantalla({super.key});

  @override
  State<ContactosPantalla> createState() => _ContactosPantallaState();
}

class _ContactosPantallaState extends State<ContactosPantalla> {
  List<Map<String, dynamic>> _contactos = [];
  bool _cargando = true;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = (await _s.api.get('/contactos') as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _contactos = l);
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _editar([Map<String, dynamic>? c]) async {
    final datos = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _DialogoContacto(contacto: c),
    );
    if (datos == null) return;
    try {
      if (c == null) {
        await _s.api.post('/contactos', datos);
      } else {
        await _s.api.put('/contactos/${c['id']}', datos);
      }
      await _cargar();
      await _s.guardarDatosEmergencia(); // para el botón sin internet
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _borrar(Map<String, dynamic> c) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('¿Quitar a ${c['nombre']} de tus contactos de confianza?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Quitar')),
        ],
      ),
    );
    if (si != true) return;
    try {
      await _s.api.delete('/contactos/${c['id']}');
      await _cargar();
      await _s.guardarDatosEmergencia();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lleno = _contactos.length >= maxContactos;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contactos'),
        actions: const [Padding(padding: EdgeInsets.only(right: 8), child: BotonEmergencia(compacto: true))],
      ),
      floatingActionButton: lleno || _cargando
          ? null
          : FloatingActionButton.extended(
              key: const Key('contacto_agregar'),
              onPressed: () => _editar(),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Agregar'),
            ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : Centrado(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  Text(
                    'Si usas el botón de emergencia, te preguntaremos si quieres avisarles por mensaje. '
                    'Puedes tener hasta $maxContactos.',
                  ),
                  const SizedBox(height: 16),
                  if (_contactos.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Todavía no tienes contactos de confianza.', textAlign: TextAlign.center),
                    ),
                  for (final c in _contactos)
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person)),
                        title: Text(c['nombre'] as String),
                        subtitle: Text([c['parentesco'], c['telefono']].whereType<String>().join(' · ')),
                        onTap: () => _editar(c),
                        trailing: IconButton(
                          tooltip: 'Quitar',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _borrar(c),
                        ),
                      ),
                    ),
                  if (lleno)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Ya tienes el máximo de contactos.', textAlign: TextAlign.center),
                    ),
                ],
              ),
            ),
    );
  }
}

class _DialogoContacto extends StatefulWidget {
  const _DialogoContacto({this.contacto});
  final Map<String, dynamic>? contacto;

  @override
  State<_DialogoContacto> createState() => _DialogoContactoState();
}

class _DialogoContactoState extends State<_DialogoContacto> {
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.contacto?['nombre'] as String?);
  late final _telefono = TextEditingController(text: widget.contacto?['telefono'] as String?);
  late final _parentesco = TextEditingController(text: widget.contacto?['parentesco'] as String?);

  @override
  void dispose() {
    _nombre.dispose();
    _telefono.dispose();
    _parentesco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.contacto == null ? 'Nuevo contacto' : 'Editar contacto'),
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            key: const Key('contacto_nombre'),
            controller: _nombre,
            decoration: const InputDecoration(labelText: 'Nombre'),
            textCapitalization: TextCapitalization.words,
            validator: (v) => (v == null || v.trim().length < 2) ? 'Escribe su nombre' : null,
          ),
          TextFormField(
            key: const Key('contacto_telefono'),
            controller: _telefono,
            decoration: const InputDecoration(labelText: 'Teléfono'),
            keyboardType: TextInputType.phone,
            validator: (v) {
              final t = (v ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
              return RegExp(r'^\+?[0-9]{10,15}$').hasMatch(t) ? null : 'Teléfono inválido (10 dígitos)';
            },
          ),
          TextFormField(
            key: const Key('contacto_parentesco'),
            controller: _parentesco,
            decoration: const InputDecoration(labelText: 'Parentesco (opcional)', hintText: 'Mamá, amigo…'),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          key: const Key('contacto_guardar'),
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, {
              'nombre': _nombre.text.trim(),
              'telefono': _telefono.text.trim(),
              if (_parentesco.text.trim().isNotEmpty) 'parentesco': _parentesco.text.trim(),
            });
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
