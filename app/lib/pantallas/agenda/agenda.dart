import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../servicios/recordatorios.dart';
import '../../tema.dart';
import '../../util/fechas.dart';
import '../../widgets/comunes.dart';
import 'perfil_psicologo.dart';

const modalidades = {'presencial': 'Presencial', 'videollamada': 'Videollamada', 'ambas': 'Presencial y videollamada'};
const razonesRechazo = {
  'agenda_llena': 'su agenda está llena',
  'fuera_especialidad': 'tu caso está fuera de su especialidad',
  'conflicto_interes': 'hay un conflicto de interés',
  'otra': 'no puede atenderte',
};

String precio(num p) => '\$${p % 1 == 0 ? p.toInt() : p.toStringAsFixed(2)}';

/// Pestaña Agenda (RF11, RF12): buscar psicólogo y mis citas.
class AgendaPantalla extends StatelessWidget {
  const AgendaPantalla({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Column(children: [
        TabBar(tabs: [Tab(text: 'Buscar psicólogo'), Tab(text: 'Mis citas')]),
        Expanded(child: TabBarView(children: [DirectorioVista(), MisCitasVista()])),
      ]),
    );
  }
}

// ---------------- Directorio ----------------

class DirectorioVista extends StatefulWidget {
  const DirectorioVista({super.key});

  @override
  State<DirectorioVista> createState() => _DirectorioVistaState();
}

class _DirectorioVistaState extends State<DirectorioVista> {
  List<Map<String, dynamic>>? _lista;
  List<String> _especialidades = [];
  String? _especialidad;
  String? _modalidad;
  String _orden = 'calificacion';
  String? _error;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _s.api.get('/psicologos/especialidades').then((e) {
      if (mounted) setState(() => _especialidades = (e as List).cast<String>());
    }, onError: (_) {});
    _cargar();
  }

  Future<void> _cargar() async {
    final q = <String, String>{
      'orden': _orden,
      'especialidad': ?_especialidad,
      'modalidad': ?_modalidad,
    };
    try {
      final l = await _s.api.get(Uri(path: '/psicologos', queryParameters: q).toString()) as List;
      if (mounted) {
        setState(() {
          _lista = l.cast<Map<String, dynamic>>();
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo cargar el directorio. Desliza hacia abajo para reintentar.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _lista;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: Centrado(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            DropdownButtonFormField<String?>(
              key: const Key('filtro_especialidad'),
              isExpanded: true,
              initialValue: _especialidad,
              decoration: const InputDecoration(labelText: 'Especialidad', isDense: true),
              items: [
                const DropdownMenuItem(value: null, child: Text('Todas')),
                for (final e in _especialidades) DropdownMenuItem(value: e, child: Text(e)),
              ],
              onChanged: (v) {
                setState(() => _especialidad = v);
                _cargar();
              },
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final m in const ['presencial', 'videollamada'])
                FilterChip(
                  label: Text(modalidades[m]!),
                  selected: _modalidad == m,
                  onSelected: (v) {
                    setState(() => _modalidad = v ? m : null);
                    _cargar();
                  },
                ),
              ChoiceChip(
                label: Text(_orden == 'precio' ? 'Menor precio' : 'Mejor calificados'),
                avatar: const Icon(Icons.swap_vert, size: 18),
                selected: false,
                onSelected: (_) {
                  setState(() => _orden = _orden == 'precio' ? 'calificacion' : 'precio');
                  _cargar();
                },
              ),
            ]),
            const SizedBox(height: 8),
            if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!)),
            if (lista == null && _error == null) const Center(child: CircularProgressIndicator()),
            if (lista != null && lista.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No hay psicólogos con esos filtros todavía.', textAlign: TextAlign.center),
              ),
            for (final p in lista ?? const <Map<String, dynamic>>[]) TarjetaPsicologo(datos: p),
          ],
        ),
      ),
    );
  }
}

class Estrellas extends StatelessWidget {
  const Estrellas(this.valor, {super.key, this.tamano = 16});
  final num? valor;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final v = (valor ?? 0).toDouble();
    return Semantics(
      label: valor == null ? 'Sin calificaciones' : '${v.toStringAsFixed(1)} de 5 estrellas',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          Icon(v >= i ? Icons.star : (v >= i - 0.5 ? Icons.star_half : Icons.star_border),
              size: tamano, color: ColoresAurora.sol),
      ]),
    );
  }
}

class TarjetaPsicologo extends StatelessWidget {
  const TarjetaPsicologo({super.key, required this.datos});
  final Map<String, dynamic> datos;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final n = datos['num_calificaciones'] as int;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => PerfilPsicologoPantalla(id: datos['id'] as int)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: ColoresAurora.lavanda,
              child: Text((datos['nombre'] as String).characters.first.toUpperCase(), style: texto.titleLarge),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(datos['nombre'] as String, style: texto.titleMedium),
                Text(datos['especialidad'] as String),
                const SizedBox(height: 4),
                Row(children: [
                  Estrellas(datos['calificacion'] as num?),
                  const SizedBox(width: 4),
                  Text(n == 0 ? 'Nuevo' : '($n)', style: texto.bodySmall),
                ]),
                const SizedBox(height: 4),
                Text(
                  '${precio(datos['precio_mxn'] as num)} por cita · ${modalidades[datos['modalidad']]}'
                  '${datos['municipio'] != null ? ' · ${datos['municipio']}' : ''}',
                  style: texto.bodySmall,
                ),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      ),
    );
  }
}

// ---------------- Mis citas ----------------

class MisCitasVista extends StatefulWidget {
  const MisCitasVista({super.key});

  @override
  State<MisCitasVista> createState() => _MisCitasVistaState();
}

class _MisCitasVistaState extends State<MisCitasVista> {
  List<Map<String, dynamic>>? _citas;
  bool _fallo = false;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = await _s.api.get('/citas') as List;
      if (!mounted) return;
      setState(() {
        _citas = l.cast<Map<String, dynamic>>();
        _fallo = false;
      });
      sincronizarAvisos(context.read<Recordatorios>(), 'paciente', _citas!);
    } catch (_) {
      if (mounted) setState(() => _fallo = true);
    }
  }

  /// RF49: si un psicólogo lo rechazó, se le sugieren otros (primero de la misma especialidad).
  Future<void> _sugerencias(Map<String, dynamic> c) async {
    List<Map<String, dynamic>> lista;
    try {
      lista = (await _s.api.get('/psicologos/${c['psicologo_id']}/sugerencias') as List).cast<Map<String, dynamic>>();
    } catch (e) {
      if (mounted) mostrarError(context, e);
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text('Otros psicólogos para ti', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (lista.isEmpty)
              const Text('Por ahora no hay otros psicólogos disponibles. Busca en "Buscar psicólogo" más adelante.')
            else
              for (final p in lista) TarjetaPsicologo(datos: p),
          ],
        ),
      ),
    );
    await _cargar();
  }

  Future<void> _cancelar(Map<String, dynamic> c) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar cita'),
        content: Text('¿Cancelar tu cita con ${c['psicologo_nombre']}? Si falta menos de 1 hora, no hay reembolso.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sí, cancelar')),
        ],
      ),
    );
    if (si != true) return;
    try {
      final r = await _s.api.post('/citas/${c['id']}/cancelar') as Map<String, dynamic>;
      if (mounted) avisar(context, r['mensaje'] as String);
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _reprogramar(Map<String, dynamic> c) async {
    final cambio = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => PerfilPsicologoPantalla(id: c['psicologo_id'] as int, reprogramarCita: c),
    ));
    if (cambio == true) await _cargar();
  }

  Future<void> _calificar(Map<String, dynamic> c) async {
    final r = await showDialog<(int, String)>(context: context, builder: (_) => const _DialogoCalificar());
    if (r == null) return;
    try {
      await _s.api.post('/citas/${c['id']}/calificar', {'estrellas': r.$1, if (r.$2.trim().isNotEmpty) 'comentario': r.$2});
      if (mounted) avisar(context, '¡Gracias por calificar!');
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _permiso(Map<String, dynamic> c) async {
    final animo = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Compartir mi ánimo'),
        content: Text('¿Quieres que ${c['psicologo_nombre']} pueda ver tu historial de ánimo (solo las caritas, '
            'no tus notas)? Puedes cambiarlo cuando quieras.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No compartir')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sí, compartir')),
        ],
      ),
    );
    if (animo == null) return;
    try {
      await _s.api.put('/psicologos/${c['psicologo_id']}/permisos', {'animo': animo});
      if (mounted) {
        avisar(context, animo ? 'Listo: tu psicólogo puede ver tu ánimo.' : 'Listo: tu ánimo ya no se comparte.');
      }
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final citas = _citas;
    if (citas == null) {
      return Center(
        child: _fallo
            ? TextButton(onPressed: _cargar, child: const Text('No se pudieron cargar tus citas. Reintentar'))
            : const CircularProgressIndicator(),
      );
    }
    final ahora = DateTime.now();
    final proximas = citas.where((c) => c['estado'] == 'agendada').toList()
      ..sort((a, b) => (a['inicio'] as String).compareTo(b['inicio'] as String));
    final pasadas = citas.where((c) => c['estado'] != 'agendada').toList();
    return RefreshIndicator(
      onRefresh: _cargar,
      child: Centrado(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            if (citas.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Todavía no tienes citas. Busca un psicólogo en la otra pestaña.', textAlign: TextAlign.center),
              ),
            if (proximas.isNotEmpty) Text('Próximas', style: Theme.of(context).textTheme.titleMedium),
            for (final c in proximas)
              _TarjetaCita(
                c: c,
                acciones: [
                  if (fechaLocal(c['inicio'] as String).difference(ahora) > const Duration(hours: 1))
                    TextButton(onPressed: () => _reprogramar(c), child: const Text('Cambiar horario')),
                  TextButton(onPressed: () => _cancelar(c), child: const Text('Cancelar')),
                  if (c['relacion_estado'] == 'activa' || c['relacion_estado'] == 'pendiente')
                    TextButton(onPressed: () => _permiso(c), child: const Text('Compartir ánimo')),
                ],
              ),
            if (pasadas.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Anteriores', style: Theme.of(context).textTheme.titleMedium),
            ],
            for (final c in pasadas)
              _TarjetaCita(
                c: c,
                acciones: [
                  if (c['estado'] == 'completada' && c['calificada'] != true)
                    FilledButton.tonal(onPressed: () => _calificar(c), child: const Text('Calificar')),
                  if (c['motivo_rechazo'] != null)
                    FilledButton.tonal(
                      onPressed: () => _sugerencias(c),
                      child: const Text('Ver otros psicólogos'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

const estadosCita = {
  'agendada': 'Agendada',
  'cancelada': 'Cancelada',
  'completada': 'Realizada',
  'no_se_presento': 'No asististe',
};

class _TarjetaCita extends StatelessWidget {
  const _TarjetaCita({required this.c, required this.acciones});
  final Map<String, dynamic> c;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) {
    final f = fechaNayarit(c['inicio_local'] as String);
    final texto = Theme.of(context).textTheme;
    String estado = estadosCita[c['estado']] ?? c['estado'] as String;
    if (c['estado'] == 'cancelada') {
      estado = c['motivo_rechazo'] != null
          ? 'Cancelada: ${razonesRechazo[c['motivo_rechazo']]}. Te sugerimos buscar otro psicólogo.'
          : 'Cancelada por ${c['cancelada_por'] == 'psicologo' ? 'el psicólogo' : 'ti'}';
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c['psicologo_nombre'] as String, style: texto.titleMedium),
          Text('${diaLargo(f)}, ${hora(f)} h · ${modalidades[c['modalidad']]}'),
          if (c['direccion_consultorio'] != null) Text(c['direccion_consultorio'] as String, style: texto.bodySmall),
          Text(estado, style: texto.bodySmall),
          if (acciones.isNotEmpty) Wrap(alignment: WrapAlignment.end, spacing: 4, children: acciones),
          if (acciones.isEmpty) const SizedBox(height: 8),
        ]),
      ),
    );
  }
}

class _DialogoCalificar extends StatefulWidget {
  const _DialogoCalificar();

  @override
  State<_DialogoCalificar> createState() => _DialogoCalificarState();
}

class _DialogoCalificarState extends State<_DialogoCalificar> {
  int _estrellas = 0;
  final _comentario = TextEditingController();

  @override
  void dispose() {
    _comentario.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('¿Cómo te fue en tu cita?'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 1; i <= 5; i++)
            IconButton(
              key: Key('estrella_$i'),
              tooltip: '$i estrellas',
              onPressed: () => setState(() => _estrellas = i),
              icon: Icon(i <= _estrellas ? Icons.star : Icons.star_border, color: ColoresAurora.sol, size: 32),
            ),
        ]),
        TextField(
          controller: _comentario,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Comentario (opcional)'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _estrellas == 0 ? null : () => Navigator.pop(context, (_estrellas, _comentario.text)),
          child: const Text('Enviar'),
        ),
      ],
    );
  }
}

/// Programa los avisos de las citas agendadas (un día y una hora antes, RF13).
void sincronizarAvisos(Recordatorios r, String grupo, List<Map<String, dynamic>> citas) {
  r
      .sincronizarCitas(grupo, [
        for (final c in citas)
          if (c['estado'] == 'agendada') AvisoCita(c['id'] as int, fechaLocal(c['inicio'] as String)),
      ])
      .ignore();
}
