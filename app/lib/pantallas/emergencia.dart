import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../config.dart';
import '../estado/sesion.dart';
import '../tema.dart';
import '../widgets/lanzador.dart';
import '../widgets/ubicador.dart';

enum _Paso { confirmar, contactos, listo }

/// Flujo del botón de emergencia (RF14, RF35):
/// confirmar → llamar a la línea de crisis y registrar la alerta → preguntar por los contactos.
/// Si no hay internet, usa los datos guardados en el celular y manda el SMS desde el propio teléfono.
class EmergenciaPantalla extends StatefulWidget {
  const EmergenciaPantalla({super.key});

  @override
  State<EmergenciaPantalla> createState() => _EmergenciaPantallaState();
}

class _EmergenciaPantallaState extends State<EmergenciaPantalla> {
  _Paso _paso = _Paso.confirmar;
  bool _trabajando = false;
  int? _alertaId;
  String _telefono = telefonoEmergencias;
  String _nombreLinea = 'Emergencias';
  List<Map<String, dynamic>> _contactos = [];
  String _textoSms = '';
  String? _aviso;
  Future<Ubicacion?>? _buscando; // se empieza a buscar al abrir la pantalla, para no perder tiempo
  Ubicacion? _ubicacion;

  Sesion get _sesion => context.read<Sesion>();
  Lanzador get _lanzador => context.read<Lanzador>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _buscando ??= context.read<Ubicador>().obtener().then((u) => _ubicacion = u);
  }

  /// Espera la ubicación como máximo [limite]; la llamada de ayuda no se retrasa más.
  Future<Ubicacion?> _ubicacionRapida([Duration limite = const Duration(seconds: 3)]) async {
    if (_ubicacion != null) return _ubicacion;
    try {
      return await _buscando!.timeout(limite);
    } catch (_) {
      return null;
    }
  }

  Future<void> _confirmar() async {
    setState(() => _trabajando = true);

    // Datos guardados en el celular (sirven aunque no haya internet)
    final guardados = await _sesion.datosEmergenciaGuardados();
    if (guardados != null) _usarDatos(guardados);

    // Registrar la alerta en el backend (si hay internet)
    final ubicacion = await _ubicacionRapida(const Duration(seconds: 2));
    final registro = _sesion.api.post('/emergencia', {
      'confirmado': true,
      if (ubicacion != null) 'ubicacion': ubicacion.toJson(),
    }).then<Map<String, dynamic>?>(
      (d) => d as Map<String, dynamic>,
      onError: (_) => null,
    );

    await _lanzador.llamar(_telefono);

    final d = await registro;
    if (!mounted) return;
    if (d != null) {
      _alertaId = d['alerta_id'] as int?;
      _usarDatos(d);
    } else {
      _aviso = 'No hay conexión: tu alerta no se pudo registrar, pero puedes llamar y avisar a tus contactos.';
    }
    setState(() {
      _trabajando = false;
      _paso = _contactos.isNotEmpty ? _Paso.contactos : _Paso.listo;
    });
  }

  void _usarDatos(Map<String, dynamic> d) {
    final linea = d['linea_crisis'] as Map<String, dynamic>?;
    final tel = linea?['telefono'] as String?;
    if (tel != null && tel.isNotEmpty) {
      _telefono = tel;
      _nombreLinea = (linea?['nombre'] as String?) ?? _nombreLinea;
    }
    final contactos = d['contactos'];
    if (contactos is List) _contactos = contactos.cast<Map<String, dynamic>>();
    final sms = d['texto_sms'] as String?;
    if (sms != null) _textoSms = sms;
  }

  Future<void> _avisarContactos(bool acepta) async {
    setState(() => _trabajando = true);
    if (_alertaId != null) {
      try {
        await _sesion.api.post('/emergencia/$_alertaId/contactos', {'acepta': acepta});
      } on ApiError {
        // no frena el aviso por SMS
      }
    }
    if (acepta) {
      final texto = (_textoSms.isNotEmpty
              ? _textoSms
              : '${_sesion.nombreCorto} activó el botón de emergencia de Aurora y necesita apoyo. Ubicación: {ubicacion}')
          .replaceAll('{ubicacion}', (await _ubicacionRapida(const Duration(seconds: 1)))?.enlaceMapa ?? 'no disponible');
      await _lanzador.sms([for (final c in _contactos) c['telefono'] as String], texto);
    }
    if (!mounted) return;
    setState(() {
      _trabajando = false;
      _paso = _Paso.listo;
    });
  }

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Ayuda')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: switch (_paso) {
            _Paso.confirmar => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.favorite_rounded, color: ColoresAurora.emergencia, size: 72),
                  const SizedBox(height: 16),
                  Text('¿Necesitas ayuda ahora?', style: texto.headlineSmall, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  const Text(
                    'Vamos a llamar a la línea de ayuda y registrar tu alerta, con tu ubicación si el celular '
                    'la tiene, para que te puedan apoyar.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: ColoresAurora.emergencia),
                    onPressed: _trabajando ? null : _confirmar,
                    icon: const Icon(Icons.call),
                    label: Text(_trabajando ? 'Llamando…' : 'Sí, llamar ahora'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _trabajando ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            _Paso.contactos => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_aviso != null) ...[Text(_aviso!, textAlign: TextAlign.center), const SizedBox(height: 16)],
                  Text('¿Avisamos a tus contactos de confianza?',
                      style: texto.headlineSmall, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  Text(_contactos.map((c) => c['nombre']).join(', '), textAlign: TextAlign.center),
                  const SizedBox(height: 32),
                  FilledButton(
                    onPressed: _trabajando ? null : () => _avisarContactos(true),
                    child: const Text('Sí, avisarles'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _trabajando ? null : () => _avisarContactos(false),
                    child: const Text('No por ahora'),
                  ),
                ],
              ),
            _Paso.listo => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_aviso != null && _contactos.isEmpty) ...[
                    Text(_aviso!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                  ],
                  Text('Aquí estamos contigo.', style: texto.headlineSmall, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  const Text('Si la llamada no se abrió, puedes volver a intentarlo aquí.', textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: ColoresAurora.emergencia),
                    onPressed: () => _lanzador.llamar(_telefono),
                    icon: const Icon(Icons.call),
                    label: Text('Llamar a $_nombreLinea ($_telefono)'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver')),
                ],
              ),
          },
        ),
      ),
    );
  }
}
