import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../widgets/comunes.dart';
import '../agenda/agenda.dart' show modalidades, precio;

/// Administración (RF40): aprobar o rechazar psicólogos después de revisar su cédula.
class AdminPsicologosPantalla extends StatefulWidget {
  const AdminPsicologosPantalla({super.key});

  @override
  State<AdminPsicologosPantalla> createState() => _AdminPsicologosPantallaState();
}

class _AdminPsicologosPantallaState extends State<AdminPsicologosPantalla> {
  List<Map<String, dynamic>>? _lista;
  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = await _s.api.get('/admin/psicologos?estado=pendiente') as List;
      if (mounted) setState(() => _lista = l.cast<Map<String, dynamic>>());
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _decidir(Map<String, dynamic> p, bool aprobar) async {
    String? motivo;
    if (!aprobar) {
      final c = TextEditingController();
      motivo = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Motivo del rechazo'),
          content: TextField(
            key: const Key('admin_motivo'),
            controller: c,
            maxLength: 255,
            decoration: const InputDecoration(hintText: 'Ej. La cédula no coincide con el nombre'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Rechazar')),
          ],
        ),
      );
      if (motivo == null || motivo.isEmpty) return;
    }
    try {
      await _s.api.post('/admin/psicologos/${p['id']}/decision', {'aprobar': aprobar, 'motivo': ?motivo});
      if (mounted) avisar(context, aprobar ? '${p['nombre']} aprobado' : 'Solicitud rechazada');
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _lista;
    return Scaffold(
      appBar: AppBar(title: const Text('Aprobar psicólogos')),
      body: lista == null
          ? const Center(child: CircularProgressIndicator())
          : lista.isEmpty
          ? const Center(child: Text('No hay solicitudes pendientes.'))
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const Text('Revisa cada cédula en el Registro Nacional de Profesionistas antes de aprobar.'),
                for (final p in lista)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p['nombre'] as String, style: Theme.of(context).textTheme.titleMedium),
                          SelectableText('Cédula: ${p['cedula']}'),
                          Text(
                            '${p['especialidad']} · ${precio(p['precio_mxn'] as num)} · ${modalidades[p['modalidad']]}',
                          ),
                          if (p['direccion_consultorio'] != null) Text('Consultorio: ${p['direccion_consultorio']}'),
                          Text(
                            [p['correo'], p['telefono']].whereType<String>().join(' · '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 4,
                            children: [
                              TextButton(onPressed: () => _decidir(p, false), child: const Text('Rechazar')),
                              FilledButton.tonal(onPressed: () => _decidir(p, true), child: const Text('Aprobar')),
                            ],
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
