import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../tema.dart';
import '../servicios/recordatorios.dart';
import '../util/fechas.dart';
import '../widgets/caritas.dart';
import '../widgets/comunes.dart';
import '../widgets/grafica_animo.dart';
import 'ajustes.dart';
import 'avatar.dart';
import 'ayuda/soporte.dart';
import 'contactos.dart';
import 'mis_datos.dart';
import 'psicologo/admin.dart';
import 'psicologo/panel.dart';
import 'tutor.dart';

/// Perfil: avatar, historial de ánimo, contactos de confianza, cerrar sesión y borrar cuenta (RF26).
class PerfilPantalla extends StatefulWidget {
  const PerfilPantalla({super.key});

  @override
  State<PerfilPantalla> createState() => _PerfilPantallaState();
}

class _PerfilPantallaState extends State<PerfilPantalla> {
  Map<String, dynamic>? _avatar;
  List<Map<String, dynamic>> _animo = [];
  Hora? _recordatorio; // null = apagado

  static const kRecordatorio = 'recordatorio_animo';
  Recordatorios get _rec => context.read<Recordatorios>();

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
    _leerRecordatorio();
  }

  Future<void> _leerRecordatorio() async {
    final h = Hora.leer(await _s.api.almacen.leer(kRecordatorio));
    if (mounted) setState(() => _recordatorio = h);
  }

  Future<void> _cambiarRecordatorio(Hora? hora) async {
    if (hora == null) {
      await _rec.cancelar();
      await _s.api.almacen.borrar(kRecordatorio);
      if (mounted) setState(() => _recordatorio = null);
      return;
    }
    final ok = await _rec.programar(hora);
    if (!mounted) return;
    if (!ok) {
      mostrarError(context, 'Para recibir el recordatorio, permite las notificaciones de Aurora en tu celular.');
      return;
    }
    await _s.api.almacen.escribir(kRecordatorio, hora.toString());
    if (mounted) setState(() => _recordatorio = hora);
  }

  Future<void> _elegirHora() async {
    final actual = _recordatorio ?? const Hora(20, 0);
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: actual.hora, minute: actual.minuto),
      helpText: 'Hora del recordatorio',
    );
    if (t != null) await _cambiarRecordatorio(Hora(t.hour, t.minute));
  }

  Future<void> _salir() async {
    if (_recordatorio != null) await _cambiarRecordatorio(null);
    await _s.cerrarSesion();
  }

  Future<void> _cargar() async {
    try {
      final a = await _s.api.get('/avatar') as Map<String, dynamic>;
      final h = (await _s.api.get('/animo?dias=30') as List).cast<Map<String, dynamic>>();
      if (mounted) {
        setState(() {
          _avatar = a;
          _animo = h;
        });
      }
    } catch (_) {
      // sin conexión: se muestra lo básico
    }
  }

  Future<void> _borrarCuenta() async {
    final contrasena = await showDialog<String>(context: context, builder: (_) => const _DialogoBorrar());
    if (contrasena == null) return;
    try {
      await _s.borrarCuenta(contrasena);
      await _rec.cancelar();
      await _s.api.almacen.borrar(kRecordatorio);
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Sesion>();
    final u = s.usuario ?? const {};
    final texto = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: Centrado(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 96),
          children: [
            Center(
              child: VistaAvatar(
                tipo: (_avatar?['tipo_base'] as String?) ?? 'persona',
                color: colorDeHex((_avatar?['configuracion'] as Map?)?['color'] as String?),
                tamano: 96,
                puestos: (((_avatar?['configuracion'] as Map?)?['cosmeticos'] as List?) ?? const []).cast<String>(),
              ),
            ),
            const SizedBox(height: 8),
            Text(u['nombre'] as String? ?? '', style: texto.titleLarge, textAlign: TextAlign.center),
            Text([u['correo'], u['telefono']].whereType<String>().join(' · '),
                style: texto.bodySmall, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Card(
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.face_retouching_natural),
                  title: const Text('Mi avatar'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final cambio = await Navigator.of(context)
                        .push<bool>(MaterialPageRoute(builder: (_) => const AvatarPantalla(editando: true)));
                    if (cambio == true) _cargar();
                  },
                ),
                const Divider(height: 1),
                if (u['es_menor'] == true) ...[
                  ListTile(
                    leading: const Icon(Icons.family_restroom),
                    title: const Text('Mi tutor'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const TutorPantalla(editando: true))),
                  ),
                  const Divider(height: 1),
                ],
                ListTile(
                  leading: const Icon(Icons.psychology_alt_outlined),
                  title: Text(u['rol'] == 'psicologo' ? 'Panel del psicólogo' : 'Soy psicólogo'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const ModoPsicologoPantalla())),
                ),
                const Divider(height: 1),
                if (u['rol'] == 'admin') ...[
                  ListTile(
                    leading: const Icon(Icons.admin_panel_settings_outlined),
                    title: const Text('Administración'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const AdminPantalla())),
                  ),
                  const Divider(height: 1),
                ],
                ListTile(
                  leading: const Icon(Icons.people_alt_outlined),
                  title: const Text('Contactos de confianza'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const ContactosPantalla())),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.tune),
                  title: const Text('Ajustes y accesibilidad'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const AjustesPantalla())),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.folder_shared_outlined),
                  title: const Text('Mis datos'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const MisDatosPantalla())),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.help_outline),
                  title: const Text('Ayuda y soporte'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const AyudaPantalla())),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            if (context.read<Recordatorios>().disponible) ...[
              Card(
                child: SwitchListTile(
                  key: const Key('recordatorio_switch'),
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Recordatorio diario'),
                  subtitle: Text(_recordatorio == null
                      ? 'Un aviso al día para registrar tu ánimo'
                      : 'Todos los días a las $_recordatorio'),
                  value: _recordatorio != null,
                  onChanged: (v) => v ? _elegirHora() : _cambiarRecordatorio(null),
                ),
              ),
              if (_recordatorio != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: _elegirHora, child: const Text('Cambiar hora')),
                ),
              const SizedBox(height: 16),
            ],
            Text('Mi ánimo', style: texto.titleMedium),
            const SizedBox(height: 8),
            if (_animo.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Últimas 2 semanas', style: texto.bodySmall),
                    const SizedBox(height: 8),
                    GraficaAnimo(registros: _animo),
                  ]),
                ),
              ),
            if (_animo.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Aún no hay registros. Puedes registrar tu ánimo en Inicio.'),
              )
            else
              Card(
                child: Column(children: [
                  for (final r in _animo.take(10))
                    ListTile(
                      dense: true,
                      leading: Carita(r['valor'] as int),
                      title: Text(caritas[r['valor']]!.$2),
                      subtitle: r['nota'] != null ? Text(r['nota'] as String, maxLines: 2) : null,
                      trailing: Text(fechaCorta(fechaLocal(r['creado_en'] as String)), style: texto.bodySmall),
                    ),
                ]),
              ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _salir,
              icon: const Icon(Icons.logout),
              label: const Text('Cerrar sesión'),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('borrar_cuenta'),
              style: TextButton.styleFrom(foregroundColor: ColoresAurora.emergencia),
              onPressed: _borrarCuenta,
              child: const Text('Borrar mi cuenta y mis datos'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogoBorrar extends StatefulWidget {
  const _DialogoBorrar();

  @override
  State<_DialogoBorrar> createState() => _DialogoBorrarState();
}

class _DialogoBorrarState extends State<_DialogoBorrar> {
  final _contrasena = TextEditingController();
  final _confirmacion = TextEditingController();

  @override
  void dispose() {
    _contrasena.dispose();
    _confirmacion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listo = _confirmacion.text.trim() == 'BORRAR' && _contrasena.text.isNotEmpty;
    return AlertDialog(
      title: const Text('Borrar cuenta'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text(
          'Se borrarán tu cuenta, tus conversaciones, tus registros de ánimo y tus contactos. '
          'Esto no se puede deshacer.',
        ),
        TextField(
          key: const Key('borrar_contrasena'),
          controller: _contrasena,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Tu contraseña'),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          key: const Key('borrar_confirmacion'),
          controller: _confirmacion,
          decoration: const InputDecoration(labelText: 'Escribe BORRAR para confirmar'),
          onChanged: (_) => setState(() {}),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          key: const Key('borrar_confirmar'),
          style: FilledButton.styleFrom(backgroundColor: ColoresAurora.emergencia),
          onPressed: listo ? () => Navigator.pop(context, _contrasena.text) : null,
          child: const Text('Borrar todo'),
        ),
      ],
    );
  }
}
