import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../estado/sesion.dart';
import '../tema.dart';
import '../widgets/boton_emergencia.dart';
import '../widgets/comunes.dart';
import '../widgets/rayito.dart';
import 'emergencia.dart';

/// Lógica de qué preguntas mostrar (la misma regla que el backend): la pregunta de "agudeza"
/// solo aparece si alguna pregunta de riesgo tuvo una respuesta distinta de 0.
List<Map<String, dynamic>> preguntasVisibles(List<Map<String, dynamic>> preguntas, Map<int, int> respuestas) {
  final hayRiesgo =
      preguntas.any((p) => p['es_tamizaje_riesgo'] == true && (respuestas[p['id'] as int] ?? 0) > 0);
  return [
    for (final p in preguntas)
      if (p['solo_si_hay_riesgo'] != true || hayRiesgo) p,
  ];
}

/// Paso 5 del registro: cuestionario inicial (RF04). El puntaje NO se muestra al usuario.
class CuestionarioPantalla extends StatefulWidget {
  const CuestionarioPantalla({super.key});

  @override
  State<CuestionarioPantalla> createState() => _CuestionarioPantallaState();
}

class _CuestionarioPantallaState extends State<CuestionarioPantalla> {
  List<Map<String, dynamic>> _cola = []; // cuestionarios pendientes
  Map<String, dynamic>? _actual;
  int? _origenId; // para las complementarias
  final Map<int, int> _resp = {};
  int _indice = 0;
  bool _cargando = true;
  bool _enviando = false;
  String? _error;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final lista = (await _s.api.get('/cuestionarios/inicial') as List).cast<Map<String, dynamic>>();
      setState(() {
        _cola = lista.skip(1).toList();
        _empezar(lista.first);
      });
    } on ApiError catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _empezar(Map<String, dynamic> c, {int? origen}) {
    _actual = c;
    _origenId = origen;
    _resp.clear();
    _indice = 0;
  }

  List<Map<String, dynamic>> get _visibles =>
      preguntasVisibles((_actual!['preguntas'] as List).cast<Map<String, dynamic>>(), _resp);

  void _responder(int valor) {
    final p = _visibles[_indice];
    setState(() {
      _resp[p['id'] as int] = valor;
      // si una respuesta cambia qué preguntas se ven, se limpian las que ya no aplican
      final ids = _visibles.map((x) => x['id']).toSet();
      _resp.removeWhere((k, _) => !ids.contains(k));
    });
    if (_indice < _visibles.length - 1) {
      setState(() => _indice++);
    } else {
      _enviar();
    }
  }

  Future<void> _enviar() async {
    setState(() => _enviando = true);
    final codigo = _actual!['codigo'] as String;
    try {
      final r = await _s.api.post('/cuestionarios/$codigo/respuestas', {
        'respuestas': [for (final e in _resp.entries) {'pregunta_id': e.key, 'valor': e.value}],
        if (_origenId != null) 'aplicacion_origen_id': _origenId,
      }) as Map<String, dynamic>;
      if (!mounted) return;
      await _siguiente(r);
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _siguiente(Map<String, dynamic> r) async {
    final acciones = (r['acciones'] as Map).cast<String, dynamic>();
    switch (r['siguiente']) {
      case 'emergencia':
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ApoyoInmediatoPantalla(acciones: acciones),
          fullscreenDialog: true,
        ));
      case 'preguntas_complementarias':
        final comp = await _s.api.get('/cuestionarios/complementarias') as Map<String, dynamic>;
        if (!mounted) return;
        setState(() => _empezar(comp, origen: r['aplicacion_id'] as int));
        return;
      default:
        if (acciones['preguntar_aviso_psicologo'] == true) {
          await _preguntarAviso(r['aplicacion_id'] as int);
        }
    }
    if (!mounted) return;
    if (_cola.isNotEmpty) {
      setState(() => _empezar(_cola.removeAt(0)));
    } else {
      await _s.refrescar(); // la app pasa al siguiente paso del registro
    }
  }

  Future<void> _preguntarAviso(int aplicacionId) async {
    final acepta = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Gracias por contarnos'),
        content: const Text(
            'Lo que sientes importa. ¿Quieres que avisemos a un psicólogo para que te contacte?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No por ahora')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sí, avisar')),
        ],
      ),
    );
    try {
      await _s.api.post('/cuestionarios/aplicaciones/$aplicacionId/aviso', {'acepta': acepta ?? false});
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('¿Cómo has estado?')),
      floatingActionButton: const BotonEmergencia(),
      body: SafeArea(child: Centrado(child: _cuerpo(context))),
    );
  }

  Widget _cuerpo(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Rayito(tamano: 100),
          const SizedBox(height: 16),
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: _cargar, child: const Text('Intentar de nuevo')),
        ]),
      );
    }
    final visibles = _visibles;
    final p = visibles[_indice];
    final opciones = (p['opciones'] as List?)?.cast<String>() ??
        (p['tipo_respuesta'] == 'si_no' ? const ['No', 'Sí'] : const ['0', '1', '2', '3']);
    final esComplementaria = _actual!['codigo'] == 'COMPLEMENTARIAS';
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Center(child: Rayito(tamano: 90)),
        const SizedBox(height: 8),
        Text(
          esComplementaria
              ? 'Gracias por tu sinceridad. Te haré unas preguntas más para saber cómo apoyarte.'
              : 'Contesta con calma. No hay respuestas buenas ni malas.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        LinearProgressIndicator(value: (_indice + 1) / visibles.length),
        const SizedBox(height: 8),
        Text('Pregunta ${_indice + 1} de ${visibles.length}', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        Text(p['texto'] as String, key: const Key('pregunta_texto'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 24),
        for (var i = 0; i < opciones.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OutlinedButton(
              key: Key('opcion_$i'),
              style: OutlinedButton.styleFrom(
                backgroundColor: _resp[p['id']] == i ? ColoresAurora.sol.withValues(alpha: 0.4) : null,
              ),
              onPressed: _enviando ? null : () => _responder(i),
              child: Text(opciones[i], textAlign: TextAlign.center),
            ),
          ),
        if (_indice > 0)
          TextButton(
            onPressed: _enviando ? null : () => setState(() => _indice--),
            child: const Text('Anterior'),
          ),
      ],
    );
  }
}

/// Se muestra cuando el tamizaje sale positivo agudo o las complementarias dan riesgo muy alto.
class ApoyoInmediatoPantalla extends StatelessWidget {
  const ApoyoInmediatoPantalla({super.key, required this.acciones});
  final Map<String, dynamic> acciones;

  @override
  Widget build(BuildContext context) {
    final linea = (acciones['linea_crisis'] as Map?)?.cast<String, dynamic>();
    return Scaffold(
      appBar: AppBar(title: const Text('Estamos contigo')),
      body: SafeArea(
        child: Centrado(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Rayito(tamano: 110, animado: false),
                const SizedBox(height: 16),
                Text('Gracias por decirnos cómo te sientes. Tu vida importa.',
                    style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                const Text(
                  'Ahora mismo lo más importante es que recibas apoyo. Si puedes, busca a alguien de confianza que esté cerca.',
                  textAlign: TextAlign.center,
                ),
                if (linea?['nombre'] != null) ...[
                  const SizedBox(height: 8),
                  Text('${linea!['nombre']}${linea['telefono'] != null ? ': ${linea['telefono']}' : ''}',
                      textAlign: TextAlign.center),
                ],
                const SizedBox(height: 24),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: ColoresAurora.emergencia),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const EmergenciaPantalla(), fullscreenDialog: true),
                  ),
                  icon: const Icon(Icons.call),
                  label: const Text('Pedir ayuda ahora'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Continuar')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
