import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../util/fechas.dart';
import '../../widgets/comunes.dart';

const iconosNotificacion = {
  'cita': Icons.event,
  'mensaje': Icons.chat_bubble_outline,
  'psicologo': Icons.psychology_alt_outlined,
  'registrar_animo': Icons.mood,
  'recordatorio': Icons.alarm,
  'sistema': Icons.info_outline,
};

/// Campana con el número de avisos sin leer. Abre la bandeja y los marca como leídos.
class CampanaNotificaciones extends StatefulWidget {
  const CampanaNotificaciones({super.key});

  @override
  State<CampanaNotificaciones> createState() => _CampanaNotificacionesState();
}

class _CampanaNotificacionesState extends State<CampanaNotificaciones> {
  int _sinLeer = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final b = await context.read<Sesion>().api.get('/notificaciones') as Map<String, dynamic>;
      if (mounted) setState(() => _sinLeer = b['sin_leer'] as int);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('campana'),
    tooltip: _sinLeer > 0 ? 'Avisos: $_sinLeer sin leer' : 'Avisos',
    onPressed: () async {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificacionesPantalla()));
      await _cargar();
    },
    icon: Badge(isLabelVisible: _sinLeer > 0, label: Text('$_sinLeer'), child: const Icon(Icons.notifications_none)),
  );
}

class NotificacionesPantalla extends StatefulWidget {
  const NotificacionesPantalla({super.key});

  @override
  State<NotificacionesPantalla> createState() => _NotificacionesPantallaState();
}

class _NotificacionesPantallaState extends State<NotificacionesPantalla> {
  List<Map<String, dynamic>>? _lista;

  @override
  void initState() {
    super.initState();
    final api = context.read<Sesion>().api;
    api
        .get('/notificaciones')
        .then(
          (b) {
            if (!mounted) return;
            setState(() => _lista = ((b as Map)['notificaciones'] as List).cast<Map<String, dynamic>>());
            if ((b['sin_leer'] as int) > 0) api.post('/notificaciones/leer').ignore();
          },
          onError: (Object e) {
            if (mounted) mostrarError(context, e);
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    final l = _lista;
    return Scaffold(
      appBar: AppBar(title: const Text('Avisos')),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : l.isEmpty
          ? const Center(child: Text('No tienes avisos.'))
          : Centrado(
              child: ListView(
                children: [
                  for (final n in l)
                    ListTile(
                      leading: Icon(iconosNotificacion[n['tipo']] ?? Icons.info_outline),
                      title: Text(
                        n['titulo'] as String,
                        style: n['leida'] == true ? null : const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(n['cuerpo'] as String),
                      trailing: Text(
                        fechaCorta(fechaLocal(n['fecha'] as String)),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
