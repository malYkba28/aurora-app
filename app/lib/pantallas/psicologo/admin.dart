import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../widgets/comunes.dart';
import '../agenda/agenda.dart' show modalidades, precio;
import '../ayuda/soporte.dart';

/// Administración (RF40): aprobar o rechazar psicólogos después de revisar su cédula.
class AdminPsicologosPantalla extends StatefulWidget {
  const AdminPsicologosPantalla({super.key, this.embebida = false});
  final bool embebida;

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
    final Widget cuerpo = lista == null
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
          );
    if (widget.embebida) return cuerpo;
    return Scaffold(
      appBar: AppBar(title: const Text('Aprobar psicólogos')),
      body: cuerpo,
    );
  }
}

/// Administración (RF40): psicólogos por aprobar, respuestas de Rayito reportadas (RF38)
/// y mensajes del chat psicólogo-paciente que la revisión automática marcó (RF29).
class AdminPantalla extends StatelessWidget {
  const AdminPantalla({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 5,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Administración'),
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: 'Psicólogos'),
            Tab(text: 'Rayito'),
            Tab(text: 'Mensajes'),
            Tab(text: 'Soporte'),
            Tab(text: 'Rechazos'),
          ],
        ),
      ),
      body: const TabBarView(
        children: [
          AdminPsicologosPantalla(embebida: true),
          _ListaRevision(
            ruta: '/admin/reportes-rayito',
            vacio: 'No hay respuestas de Rayito reportadas.',
            ayuda: 'Respuestas que los usuarios marcaron. Solo ves lo que dijo Rayito, no lo que escribió el usuario.',
          ),
          _ListaRevision(
            ruta: '/admin/mensajes-marcados',
            vacio: 'No hay mensajes marcados.',
            ayuda: 'Solo ves los mensajes que la revisión automática marcó; el resto del chat es privado.',
          ),
          AdminSoporte(),
          AdminRechazos(),
        ],
      ),
    ),
  );
}

const motivosReporte = {
  'no_ayudo': 'No le ayudó',
  'incorrecta': 'Dijo algo incorrecto',
  'riesgosa': 'Lo hizo sentir mal o en riesgo',
  'otra': 'Otra razón',
};

class _ListaRevision extends StatefulWidget {
  const _ListaRevision({required this.ruta, required this.vacio, required this.ayuda});
  final String ruta;
  final String vacio;
  final String ayuda;

  @override
  State<_ListaRevision> createState() => _ListaRevisionState();
}

class _ListaRevisionState extends State<_ListaRevision> {
  List<Map<String, dynamic>>? _lista;
  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = await _s.api.get(widget.ruta) as List;
      if (mounted) setState(() => _lista = l.cast<Map<String, dynamic>>());
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _revisado(Map<String, dynamic> x) async {
    try {
      await _s.api.post('${widget.ruta}/${x['id']}/revisado');
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _lista;
    if (l == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(widget.ayuda),
          if (l.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(widget.vacio, textAlign: TextAlign.center),
            ),
          for (final x in l)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      x.containsKey('respuesta_rayito')
                          ? '${motivosReporte[x['motivo']] ?? x['motivo']}${x['nivel_riesgo'] != null ? ' · riesgo ${x['nivel_riesgo']}' : ''}'
                          : '${x['motivo']} · lo escribió el ${x['emisor']}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    SelectableText((x['respuesta_rayito'] ?? x['texto']) as String),
                    if (x['comentario'] != null)
                      Text('Comentario: ${x['comentario']}', style: Theme.of(context).textTheme.bodySmall),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(onPressed: () => _revisado(x), child: const Text('Marcar como revisado')),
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

const razonesAdmin = {
  'agenda_llena': 'Agenda llena',
  'fuera_especialidad': 'Fuera de su especialidad',
  'conflicto_interes': 'Conflicto de interés',
  'otra': 'Otra razón',
};

/// RF49: psicólogos que rechazan a muchos pacientes nuevos (últimos 90 días).
class AdminRechazos extends StatefulWidget {
  const AdminRechazos({super.key});

  @override
  State<AdminRechazos> createState() => _AdminRechazosState();
}

class _AdminRechazosState extends State<AdminRechazos> {
  List<Map<String, dynamic>>? _lista;

  @override
  void initState() {
    super.initState();
    context
        .read<Sesion>()
        .api
        .get('/admin/rechazos')
        .then(
          (l) {
            if (mounted) setState(() => _lista = (l as List).cast<Map<String, dynamic>>());
          },
          onError: (Object e) {
            if (mounted) mostrarError(context, e);
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    final l = _lista;
    final texto = Theme.of(context).textTheme;
    if (l == null) return const Center(child: CircularProgressIndicator());
    return Centrado(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(
            'Psicólogos que en los últimos 90 días rechazaron a 5 o más pacientes nuevos y a la mitad o más. '
            'Revisa si los motivos tienen sentido y, si hace falta, contáctalos.',
            style: texto.bodySmall,
          ),
          const SizedBox(height: 8),
          if (l.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Nadie está rechazando de más.', textAlign: TextAlign.center),
            ),
          for (final p in l)
            Card(
              child: ListTile(
                title: Text(p['nombre'] as String),
                subtitle: Text(
                  [
                    if (p['correo'] != null) p['correo'] as String,
                    'Rechazó a ${p['rechazados']} de ${p['pacientes_nuevos']} pacientes nuevos',
                    for (final e in (p['razones'] as Map).entries) '${razonesAdmin[e.key] ?? e.key}: ${e.value}',
                  ].join('\n'),
                ),
                isThreeLine: true,
              ),
            ),
        ],
      ),
    );
  }
}
