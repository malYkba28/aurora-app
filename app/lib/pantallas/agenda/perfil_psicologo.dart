import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../servicios/recordatorios.dart';
import '../../util/fechas.dart';
import '../../widgets/boton_emergencia.dart';
import '../../widgets/comunes.dart';
import 'agenda.dart';

const diasSemana = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

/// Perfil de un psicólogo con sus horarios libres (RF11, RF12, RF27). También sirve para reprogramar.
class PerfilPsicologoPantalla extends StatefulWidget {
  const PerfilPsicologoPantalla({super.key, required this.id, this.reprogramarCita});
  final int id;
  final Map<String, dynamic>? reprogramarCita;

  @override
  State<PerfilPsicologoPantalla> createState() => _PerfilPsicologoPantallaState();
}

class _PerfilPsicologoPantallaState extends State<PerfilPsicologoPantalla> {
  Map<String, dynamic>? _p;
  List<Map<String, dynamic>> _horarios = [];
  String? _modalidad;
  String? _error;
  bool _enviando = false;

  Sesion get _s => context.read<Sesion>();
  bool get _reprogramando => widget.reprogramarCita != null;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final p = await _s.api.get('/psicologos/${widget.id}') as Map<String, dynamic>;
      final h = (await _s.api.get('/psicologos/${widget.id}/horarios?dias=14') as List).cast<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _p = p;
        _horarios = h;
        _modalidad = widget.reprogramarCita?['modalidad'] as String? ??
            (p['modalidad'] == 'ambas' ? null : p['modalidad'] as String);
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo cargar el perfil.');
    }
  }

  Future<void> _elegir(Map<String, dynamic> h) async {
    if (_modalidad == null) {
      mostrarError(context, 'Primero elige si quieres la cita presencial o por videollamada');
      return;
    }
    final f = fechaNayarit(h['inicio_local'] as String);
    final p = _p!;
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_reprogramando ? 'Cambiar horario' : 'Confirmar cita'),
        content: Text('${p['nombre']}\n${diaLargo(f)}, ${hora(f)} h\n${modalidades[_modalidad]}'
            '${_modalidad == 'presencial' && p['direccion_consultorio'] != null ? '\n${p['direccion_consultorio']}' : ''}'
            '${_reprogramando ? '' : '\n${precio(p['precio_mxn'] as num)}'}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Regresar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar')),
        ],
      ),
    );
    if (si != true) return;
    setState(() => _enviando = true);
    try {
      if (_reprogramando) {
        await _s.api.post('/citas/${widget.reprogramarCita!['id']}/reprogramar', {'inicio': h['inicio']});
      } else {
        await _s.api.post('/citas', {'psicologo_id': widget.id, 'inicio': h['inicio'], 'modalidad': _modalidad});
      }
      if (!mounted) return;
      context.read<Recordatorios>().pedirPermiso().ignore(); // para avisarle antes de la cita
      avisar(context, _reprogramando
            ? 'Listo, cambiamos tu cita.'
            : '¡Cita agendada! La verás en "Mis citas". El pago en la app llegará pronto.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) mostrarError(context, e);
      await _cargar(); // el horario pudo haberse ocupado
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return Scaffold(
      appBar: AppBar(
        title: Text(_reprogramando ? 'Elige otro horario' : 'Psicólogo'),
        actions: const [Padding(padding: EdgeInsets.only(right: 8), child: BotonEmergencia(compacto: true))],
      ),
      body: SafeArea(
        child: _error != null
            ? Center(child: Text(_error!))
            : p == null
                ? const Center(child: CircularProgressIndicator())
                : Centrado(child: _contenido(context, p)),
      ),
    );
  }

  Widget _contenido(BuildContext context, Map<String, dynamic> p) {
    final texto = Theme.of(context).textTheme;
    final porDia = <String, List<Map<String, dynamic>>>{};
    for (final h in _horarios) {
      final f = fechaNayarit(h['inicio_local'] as String);
      porDia.putIfAbsent(diaLargo(f), () => []).add(h);
    }
    final resenas = (p['resenas'] as List).cast<Map<String, dynamic>>();
    final n = p['num_calificaciones'] as int;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Text(p['nombre'] as String, style: texto.headlineSmall),
        Text(p['especialidad'] as String, style: texto.titleMedium),
        const SizedBox(height: 4),
        Row(children: [
          Estrellas(p['calificacion'] as num?, tamano: 20),
          const SizedBox(width: 6),
          Text(n == 0 ? 'Sin calificaciones todavía' : '${p['calificacion']} ($n)'),
        ]),
        const SizedBox(height: 8),
        Text('${precio(p['precio_mxn'] as num)} por cita de ${p['duracion_cita_min']} minutos'),
        Text(modalidades[p['modalidad']]!),
        if (p['direccion_consultorio'] != null) Text('Consultorio: ${p['direccion_consultorio']}'),
        if (p['descripcion'] != null) ...[const SizedBox(height: 12), Text(p['descripcion'] as String)],
        const Divider(height: 32),
        if (p['modalidad'] == 'ambas' && !_reprogramando) ...[
          Text('¿Cómo quieres tu cita?', style: texto.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            emptySelectionAllowed: true,
            segments: const [
              ButtonSegment(value: 'presencial', label: Text('Presencial'), icon: Icon(Icons.place_outlined)),
              ButtonSegment(value: 'videollamada', label: Text('Videollamada'), icon: Icon(Icons.videocam_outlined)),
            ],
            selected: {?_modalidad},
            onSelectionChanged: (s) => setState(() => _modalidad = s.isEmpty ? null : s.first),
          ),
          const SizedBox(height: 16),
        ],
        Text('Horarios disponibles', style: texto.titleMedium),
        Text('Hora de Nayarit', style: texto.bodySmall),
        const SizedBox(height: 8),
        if (porDia.isEmpty)
          const Text('No hay horarios libres en las próximas 2 semanas.')
        else
          for (final dia in porDia.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text(dia.key[0].toUpperCase() + dia.key.substring(1), style: texto.labelLarge),
            ),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final h in dia.value)
                ActionChip(
                  label: Text(hora(fechaNayarit(h['inicio_local'] as String))),
                  onPressed: _enviando ? null : () => _elegir(h),
                ),
            ]),
          ],
        const Divider(height: 32),
        Text('Horario semanal', style: texto.titleMedium),
        for (final b in (p['horario_semanal'] as List).cast<Map<String, dynamic>>())
          Text('${diasSemana[b['dia_semana'] as int]}: ${(b['hora_inicio'] as String).substring(0, 5)} a '
              '${(b['hora_fin'] as String).substring(0, 5)}'),
        if (resenas.isNotEmpty) ...[
          const Divider(height: 32),
          Text('Reseñas', style: texto.titleMedium),
          for (final r in resenas)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Estrellas(r['estrellas'] as num),
              subtitle: r['comentario'] != null ? Text(r['comentario'] as String) : null,
            ),
        ],
      ],
    );
  }
}
