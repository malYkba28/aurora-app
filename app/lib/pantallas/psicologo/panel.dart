import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api.dart';
import '../../estado/sesion.dart';
import '../../servicios/recordatorios.dart';
import '../../tema.dart';
import '../../util/fechas.dart';
import '../../widgets/caritas.dart';
import '../../widgets/comunes.dart';
import '../agenda/agenda.dart' show modalidades, estadosCita, sincronizarAvisos;
import '../agenda/perfil_psicologo.dart' show diasSemana;
import '../mensajes/chats_psicologo.dart';
import 'solicitud.dart';

/// Entrada al modo psicólogo desde Perfil: solicitud, estado de revisión o panel.
class ModoPsicologoPantalla extends StatefulWidget {
  const ModoPsicologoPantalla({super.key});

  @override
  State<ModoPsicologoPantalla> createState() => _ModoPsicologoPantallaState();
}

class _ModoPsicologoPantallaState extends State<ModoPsicologoPantalla> {
  Map<String, dynamic>? _perfil;
  bool _cargando = true;
  bool _sinPerfil = false;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final p = await _s.api.get('/psicologos/yo') as Map<String, dynamic>;
      setState(() {
        _perfil = p;
        _sinPerfil = false;
      });
    } on ApiError catch (e) {
      if (e.status == 404) {
        setState(() => _sinPerfil = true);
      } else if (mounted) {
        mostrarError(context, e);
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _editar() async {
    final ok = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => SolicitudPsicologoPantalla(perfil: _perfil)));
    if (ok == true) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final p = _perfil;
    if (_sinPerfil || p == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Soy psicólogo')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.psychology_alt_outlined, size: 64),
                const SizedBox(height: 12),
                const Text(
                  'Si eres psicólogo con cédula profesional, puedes dar citas en Aurora.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final ok = await Navigator.of(context)
                        .push<bool>(MaterialPageRoute(builder: (_) => const SolicitudPsicologoPantalla()));
                    if (ok == true) await _cargar();
                  },
                  child: const Text('Llenar mi solicitud'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (p['estado'] != 'aprobado') {
      final rechazado = p['estado'] == 'rechazado';
      return Scaffold(
        appBar: AppBar(title: const Text('Mi perfil profesional')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(rechazado ? Icons.error_outline : Icons.hourglass_top, size: 64),
                const SizedBox(height: 12),
                Text(
                  rechazado
                      ? 'Tu solicitud no fue aprobada: ${p['motivo_rechazo']}. Corrige tus datos para revisarla de nuevo.'
                      : p['estado'] == 'suspendido'
                      ? 'Tu perfil está suspendido. Escribe a soporte.'
                      : 'Tu solicitud está en revisión. Te avisaremos cuando esté aprobada.',
                  key: const Key('psi_estado'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                OutlinedButton(onPressed: _editar, child: const Text('Ver o corregir mis datos')),
              ],
            ),
          ),
        ),
      );
    }
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Panel del psicólogo'),
          actions: [
            IconButton(
              tooltip: 'Mensajes con pacientes',
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const ChatsPsicologoPantalla())),
              icon: const Icon(Icons.forum_outlined),
            ),
            IconButton(tooltip: 'Mi perfil profesional', onPressed: _editar, icon: const Icon(Icons.edit)),
          ],
          bottom: const TabBar(
            labelPadding: EdgeInsets.symmetric(horizontal: 2), // "Pacientes" cabe en celulares chicos
            tabs: [
              Tab(text: 'Citas'),
              Tab(text: 'Pacientes'),
              Tab(text: 'Horario'),
              Tab(text: 'Alertas'),
            ],
          ),
        ),
        body: const TabBarView(children: [_Citas(), _Pacientes(), _Horario(), _Alertas()]),
      ),
    );
  }
}

// ---------------- Citas del psicólogo ----------------

class _Citas extends StatefulWidget {
  const _Citas();

  @override
  State<_Citas> createState() => _CitasState();
}

class _CitasState extends State<_Citas> {
  List<Map<String, dynamic>>? _citas;
  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = await _s.api.get('/citas?como=psicologo') as List;
      if (!mounted) return;
      setState(() => _citas = l.cast<Map<String, dynamic>>());
      sincronizarAvisos(context.read<Recordatorios>(), 'psicologo', _citas!);
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _accion(Future<Object?> Function() f, String ok) async {
    try {
      await f();
      if (mounted) avisar(context, ok);
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _nota(Map<String, dynamic> c) async {
    final actual = (await _s.api.get('/citas/${c['id']}/nota') as Map)['texto'] as String?;
    if (!mounted) return;
    final ctrl = TextEditingController(text: actual);
    final texto = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Nota de ${c['paciente_nombre']}'),
        content: TextField(
          key: const Key('nota_texto'),
          controller: ctrl,
          maxLines: 8,
          maxLength: 8000,
          decoration: const InputDecoration(helperText: 'Solo tú la puedes ver. Se guarda cifrada.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Guardar')),
        ],
      ),
    );
    if (texto == null || texto.trim().isEmpty) return;
    await _accion(() => _s.api.put('/citas/${c['id']}/nota', {'texto': texto}), 'Nota guardada');
  }

  @override
  Widget build(BuildContext context) {
    final citas = _citas;
    if (citas == null) return const Center(child: CircularProgressIndicator());
    if (citas.isEmpty) return const Center(child: Text('Todavía no tienes citas.'));
    final ahora = DateTime.now();
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final c in citas)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c['paciente_nombre'] as String, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      '${diaLargo(fechaNayarit(c['inicio_local'] as String))}, '
                      '${hora(fechaNayarit(c['inicio_local'] as String))} h · ${modalidades[c['modalidad']]}',
                    ),
                    Text(
                      '${estadosCita[c['estado']] ?? c['estado']}'
                      '${c['relacion_estado'] == 'pendiente' ? ' · paciente nuevo por aceptar' : ''}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 4,
                      children: [
                        if (c['estado'] == 'agendada' && fechaLocal(c['inicio'] as String).isAfter(ahora))
                          TextButton(
                            onPressed: () => _accion(() => _s.api.post('/citas/${c['id']}/cancelar'), 'Cita cancelada'),
                            child: const Text('Cancelar'),
                          ),
                        if (c['estado'] == 'agendada' && !fechaLocal(c['inicio'] as String).isAfter(ahora)) ...[
                          TextButton(
                            onPressed: () => _accion(
                              () => _s.api.post('/citas/${c['id']}/cerrar', {'resultado': 'no_se_presento'}),
                              'Marcada como no se presentó',
                            ),
                            child: const Text('No se presentó'),
                          ),
                          FilledButton.tonal(
                            onPressed: () => _accion(
                              () => _s.api.post('/citas/${c['id']}/cerrar', {'resultado': 'completada'}),
                              'Cita marcada como realizada',
                            ),
                            child: const Text('Realizada'),
                          ),
                        ],
                        if (c['estado'] == 'completada')
                          TextButton.icon(
                            onPressed: () => _nota(c),
                            icon: Icon(c['tiene_nota'] == true ? Icons.sticky_note_2 : Icons.note_add_outlined),
                            label: Text(c['tiene_nota'] == true ? 'Ver nota' : 'Agregar nota'),
                          ),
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

// ---------------- Pacientes ----------------

const razones = {
  'agenda_llena': 'Mi agenda está llena',
  'fuera_especialidad': 'Está fuera de mi especialidad',
  'conflicto_interes': 'Conflicto de interés',
  'otra': 'Otra razón',
};

class _Pacientes extends StatefulWidget {
  const _Pacientes();

  @override
  State<_Pacientes> createState() => _PacientesState();
}

class _PacientesState extends State<_Pacientes> {
  List<Map<String, dynamic>>? _lista;
  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = await _s.api.get('/psicologos/yo/pacientes') as List;
      if (mounted) setState(() => _lista = l.cast<Map<String, dynamic>>());
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _responder(Map<String, dynamic> p, bool aceptar) async {
    Map<String, dynamic> datos = {'aceptar': true};
    if (!aceptar) {
      final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _DialogoRechazo());
      if (r == null) return;
      datos = {'aceptar': false, ...r};
    }
    try {
      await _s.api.post('/psicologos/yo/pacientes/${p['relacion_id']}/respuesta', datos);
      if (mounted) avisar(context, aceptar ? 'Paciente aceptado' : 'Le avisaremos y le sugeriremos otros psicólogos');
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _verAnimo(Map<String, dynamic> p) async {
    try {
      final l = (await _s.api.get('/psicologos/yo/pacientes/${p['relacion_id']}/animo') as List)
          .cast<Map<String, dynamic>>();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        builder: (_) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(title: Text('Ánimo de ${p['nombre']} (90 días)')),
              if (l.isEmpty) const ListTile(title: Text('Sin registros.')),
              for (final r in l)
                ListTile(
                  dense: true,
                  leading: Carita(r['valor'] as int),
                  title: Text(caritas[r['valor']]!.$2),
                  trailing: Text(fechaCorta(fechaLocal(r['fecha'] as String))),
                ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _lista;
    if (lista == null) return const Center(child: CircularProgressIndicator());
    if (lista.isEmpty) return const Center(child: Text('Todavía no tienes pacientes.'));
    const estados = {
      'pendiente': 'Nuevo, por aceptar',
      'activa': 'Activo',
      'rechazada': 'No aceptado',
      'terminada': 'Terminado',
    };
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final p in lista)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p['nombre'] as String, style: Theme.of(context).textTheme.titleMedium),
                    Text(estados[p['estado']] ?? p['estado'] as String),
                    if (p['proxima_cita'] != null)
                      Text(
                        'Próxima cita: ${diaLargo(fechaNayarit(p['proxima_cita'] as String))}, '
                        '${hora(fechaNayarit(p['proxima_cita'] as String))} h',
                      ),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 4,
                      children: [
                        if (p['estado'] == 'pendiente') ...[
                          TextButton(onPressed: () => _responder(p, false), child: const Text('No puedo atenderlo')),
                          FilledButton.tonal(onPressed: () => _responder(p, true), child: const Text('Aceptar')),
                        ],
                        if (p['estado'] == 'activa' && p['permiso_animo'] == true)
                          TextButton(onPressed: () => _verAnimo(p), child: const Text('Ver su ánimo')),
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

class _DialogoRechazo extends StatefulWidget {
  const _DialogoRechazo();

  @override
  State<_DialogoRechazo> createState() => _DialogoRechazoState();
}

class _DialogoRechazoState extends State<_DialogoRechazo> {
  String? _razon;
  final _explicacion = TextEditingController();

  @override
  void dispose() {
    _explicacion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listo = _razon != null && (_razon != 'otra' || _explicacion.text.trim().isNotEmpty);
    return AlertDialog(
      title: const Text('¿Por qué no puedes atenderlo?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<String>(
              groupValue: _razon,
              onChanged: (v) => setState(() => _razon = v),
              child: Column(
                children: [for (final r in razones.entries) RadioListTile<String>(value: r.key, title: Text(r.value))],
              ),
            ),
            if (_razon == 'otra')
              TextField(
                controller: _explicacion,
                maxLength: 255,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Explica la razón'),
              ),
            const Text('Se cancelarán sus citas próximas contigo y le sugeriremos otros psicólogos.'),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Regresar')),
        FilledButton(
          onPressed: listo
              ? () => Navigator.pop(context, {
                  'razon': _razon,
                  if (_explicacion.text.trim().isNotEmpty) 'explicacion': _explicacion.text.trim(),
                })
              : null,
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}

// ---------------- Horario semanal y días bloqueados ----------------

class _Horario extends StatefulWidget {
  const _Horario();

  @override
  State<_Horario> createState() => _HorarioState();
}

class _HorarioState extends State<_Horario> {
  List<Map<String, dynamic>>? _bloques;
  List<Map<String, dynamic>> _bloqueos = [];
  bool _cambios = false;
  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final b = (await _s.api.get('/psicologos/yo/disponibilidad') as List).cast<Map<String, dynamic>>();
      final q = (await _s.api.get('/psicologos/yo/bloqueos') as List).cast<Map<String, dynamic>>();
      if (mounted) {
        setState(() {
          _bloques = b;
          _bloqueos = q;
          _cambios = false;
        });
      }
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  static String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _agregar(int dia) async {
    final ini = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      helpText: '${diasSemana[dia]}: hora de inicio',
    );
    if (ini == null || !mounted) return;
    final fin = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: (ini.hour + 4) % 24, minute: ini.minute),
      helpText: '${diasSemana[dia]}: hora de fin',
    );
    if (fin == null) return;
    if (fin.hour * 60 + fin.minute <= ini.hour * 60 + ini.minute) {
      if (mounted) mostrarError(context, 'La hora de fin debe ser después de la de inicio');
      return;
    }
    setState(() {
      _bloques!.add({'dia_semana': dia, 'hora_inicio': '${_hhmm(ini)}:00', 'hora_fin': '${_hhmm(fin)}:00'});
      _cambios = true;
    });
  }

  Future<void> _guardar() async {
    try {
      await _s.api.put('/psicologos/yo/disponibilidad', _bloques!);
      if (mounted) avisar(context, 'Horario guardado');
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _bloquear() async {
    final rango = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'Días que no darás citas',
    );
    if (rango == null) return;
    String iso(DateTime d) => d.toIso8601String().substring(0, 10);
    try {
      await _s.api.post('/psicologos/yo/bloqueos', {'fecha_inicio': iso(rango.start), 'fecha_fin': iso(rango.end)});
      if (mounted) avisar(context, 'Días bloqueados. Si tenías citas esos días, cancélalas en la pestaña Citas.');
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bloques = _bloques;
    if (bloques == null) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      children: [
        const Text('Tu horario semanal en hora de Nayarit. Los pacientes solo ven los huecos libres.'),
        for (var d = 0; d < 7; d++)
          Card(
            child: ListTile(
              title: Text(diasSemana[d]),
              subtitle: Wrap(
                spacing: 6,
                children: [
                  for (final b in bloques.where((b) => b['dia_semana'] == d))
                    InputChip(
                      label: Text(
                        '${(b['hora_inicio'] as String).substring(0, 5)}–${(b['hora_fin'] as String).substring(0, 5)}',
                      ),
                      onDeleted: () => setState(() {
                        bloques.remove(b);
                        _cambios = true;
                      }),
                    ),
                  if (!bloques.any((b) => b['dia_semana'] == d)) const Text('Sin citas'),
                ],
              ),
              trailing: IconButton(
                tooltip: 'Agregar horario el ${diasSemana[d].toLowerCase()}',
                onPressed: () => _agregar(d),
                icon: const Icon(Icons.add),
              ),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton(onPressed: _cambios ? _guardar : null, child: const Text('Guardar horario')),
        const Divider(height: 32),
        Row(
          children: [
            Expanded(child: Text('Días bloqueados', style: Theme.of(context).textTheme.titleMedium)),
            TextButton.icon(onPressed: _bloquear, icon: const Icon(Icons.event_busy), label: const Text('Bloquear')),
          ],
        ),
        if (_bloqueos.isEmpty) const Text('Ninguno'),
        for (final b in _bloqueos)
          ListTile(
            leading: const Icon(Icons.block, color: ColoresAurora.emergencia),
            title: Text('${b['fecha_inicio']} a ${b['fecha_fin']}'),
            subtitle: b['motivo'] != null ? Text(b['motivo'] as String) : null,
            trailing: IconButton(
              tooltip: 'Quitar bloqueo',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                await _s.api.delete('/psicologos/yo/bloqueos/${b['id']}');
                await _cargar();
              },
            ),
          ),
      ],
    );
  }
}

// ---------------- Alertas de pacientes ----------------

class _Alertas extends StatefulWidget {
  const _Alertas();

  @override
  State<_Alertas> createState() => _AlertasState();
}

class _AlertasState extends State<_Alertas> {
  List<Map<String, dynamic>>? _lista;

  @override
  void initState() {
    super.initState();
    context
        .read<Sesion>()
        .api
        .get('/psicologos/yo/alertas')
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
    final lista = _lista;
    if (lista == null) return const Center(child: CircularProgressIndicator());
    if (lista.isEmpty) return const Center(child: Text('Sin alertas de tus pacientes en los últimos 30 días.'));
    const origenes = {
      'bot': 'Chat con Rayito',
      'boton': 'Botón de emergencia',
      'cuestionario': 'Cuestionario',
      'psicologo': 'Psicólogo',
    };
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('Contacta a tu paciente lo antes posible. Si hay riesgo inmediato, llama al 911.'),
        for (final a in lista)
          Card(
            color: a['nivel'] == 'muy_alto' ? ColoresAurora.emergencia.withValues(alpha: 0.12) : null,
            child: ListTile(
              leading: Icon(
                Icons.warning_amber_rounded,
                color: a['nivel'] == 'muy_alto' ? ColoresAurora.emergencia : ColoresAurora.durazno,
              ),
              title: Text(a['paciente'] as String),
              subtitle: Text(
                '${a['nivel'] == 'muy_alto' ? 'Riesgo muy alto' : 'Riesgo moderado'} · '
                '${origenes[a['origen']] ?? a['origen']} · ${fechaCorta(fechaLocal(a['fecha'] as String))}',
              ),
            ),
          ),
      ],
    );
  }
}
