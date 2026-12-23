import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../servicios/sonido.dart';
import '../../tema.dart';
import '../../util/fechas.dart';
import '../../widgets/comunes.dart';
import '../avatar.dart';

class LogrosPantalla extends StatefulWidget {
  const LogrosPantalla({super.key});

  @override
  State<LogrosPantalla> createState() => _LogrosPantallaState();
}

class _LogrosPantallaState extends State<LogrosPantalla> {
  List<Map<String, dynamic>>? _logros;

  @override
  void initState() {
    super.initState();
    context
        .read<Sesion>()
        .api
        .get('/logros')
        .then(
          (l) {
            if (mounted) setState(() => _logros = (l as List).cast<Map<String, dynamic>>());
          },
          onError: (Object e) {
            if (mounted) mostrarError(context, e);
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    final l = _logros;
    final n = l?.where((x) => x['obtenido'] == true).length ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(l == null ? 'Logros' : 'Logros ($n de ${l.length})')),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : Centrado(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  for (final x in l)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          x['obtenido'] == true ? Icons.emoji_events : Icons.lock_outline,
                          color: x['obtenido'] == true ? ColoresAurora.sol : Colors.grey,
                          size: 32,
                        ),
                        title: Text(x['nombre'] as String),
                        subtitle: Text(x['descripcion'] as String),
                        trailing: Soles(x['premio_soles'] as int, mas: true),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// Cantidad de Soles con el ícono del sol (el emoji no se ve en todos los celulares).
class Soles extends StatelessWidget {
  const Soles(this.cantidad, {super.key, this.mas = false, this.palabra = false});
  final int cantidad;
  final bool mas;
  final bool palabra;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${mas ? 'más ' : ''}$cantidad Soles',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.wb_sunny, size: 18, color: ColoresAurora.durazno),
        const SizedBox(width: 4),
        Text('${mas ? '+' : ''}$cantidad${palabra ? ' Soles' : ''}'),
      ],
    ),
  );
}

const iconosSlot = {'cabeza': 'Cabeza', 'cara': 'Cara', 'cuello': 'Cuello'};

/// Tienda de accesorios con Soles (RF19). Sin cajas de premios al azar.
class TiendaPantalla extends StatefulWidget {
  const TiendaPantalla({super.key});

  @override
  State<TiendaPantalla> createState() => _TiendaPantallaState();
}

class _TiendaPantallaState extends State<TiendaPantalla> {
  Map<String, dynamic>? _t;
  Map<String, dynamic>? _avatar;
  bool _ocupado = false;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final t = await _s.api.get('/tienda') as Map<String, dynamic>;
      Map<String, dynamic>? a;
      try {
        a = await _s.api.get('/avatar') as Map<String, dynamic>;
      } catch (_) {}
      if (mounted) {
        setState(() {
          _t = t;
          _avatar = a;
        });
      }
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  List<Map<String, dynamic>> get _cos => (_t!['cosmeticos'] as List).cast<Map<String, dynamic>>();

  Future<void> _hacer(Future<Object?> Function() f, [String? ok]) async {
    setState(() => _ocupado = true);
    try {
      final t = await f() as Map<String, dynamic>;
      if (mounted) setState(() => _t = t);
      if (ok != null && mounted) avisar(context, ok);
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _comprar(Map<String, dynamic> c) => _hacer(() async {
    final r = await _s.api.post('/tienda/${c['codigo']}/comprar');
    if (mounted) context.read<Sonido>().efecto('compra');
    return r;
  }, '¡Compraste ${c['nombre']}!');

  void _ponerQuitar(Map<String, dynamic> c) {
    final puestos = _cos.where((x) => x['equipado'] == true).toList();
    final nuevos = c['equipado'] == true
        ? puestos.where((x) => x['codigo'] != c['codigo'])
        : [...puestos.where((x) => x['slot'] != c['slot']), c];
    _hacer(
      () => _s.api.put('/tienda/equipar', {
        'cosmeticos': [for (final x in nuevos) x['codigo']],
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tienda'),
        actions: [
          if (t != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: Soles(t['soles'] as int, key: const Key('tienda_soles'), palabra: true)),
            ),
        ],
      ),
      body: t == null
          ? const Center(child: CircularProgressIndicator())
          : Centrado(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Center(
                    child: VistaAvatar(
                      tipo: (_avatar?['tipo_base'] as String?) ?? 'persona',
                      color: colorDeHex((_avatar?['configuracion'] as Map?)?['color'] as String?),
                      tamano: 110,
                      puestos: [
                        for (final c in _cos)
                          if (c['equipado'] == true) c['codigo'] as String,
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Gana Soles registrando tu ánimo, haciendo ejercicios y jugando.',
                    textAlign: TextAlign.center,
                  ),
                  if (t['evento'] != null) ...[
                    const SizedBox(height: 8),
                    BannerEvento(evento: (t['evento'] as Map).cast<String, dynamic>()),
                  ],
                  const SizedBox(height: 8),
                  for (final c in _cos)
                    Card(
                      child: ListTile(
                        leading: Icon(accesorios[c['codigo']]?.$1 ?? Icons.star),
                        title: Text(c['nombre'] as String),
                        subtitle: Text(
                          [
                            iconosSlot[c['slot']] ?? '',
                            if (c['evento'] != null) 'De temporada',
                            if (c['disponible_hasta'] != null) 'hasta el ${diaYMes(c['disponible_hasta'] as String)}',
                          ].join(' · '),
                        ),
                        trailing: c['tengo'] == true
                            ? FilledButton.tonal(
                                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                                onPressed: _ocupado ? null : () => _ponerQuitar(c),
                                child: Text(c['equipado'] == true ? 'Quitar' : 'Ponerme'),
                              )
                            : c['precio_soles'] == null
                            ? const Text('Por logro')
                            : OutlinedButton(
                                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                                onPressed: _ocupado || (t['soles'] as int) < (c['precio_soles'] as int)
                                    ? null
                                    : () => _comprar(c),
                                child: Soles(c['precio_soles'] as int),
                              ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// Aviso del evento de temporada (Juegos y Tienda).
class BannerEvento extends StatelessWidget {
  const BannerEvento({super.key, required this.evento, this.alTocar});
  final Map<String, dynamic> evento;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Card(
      key: const Key('banner_evento'),
      color: ColoresAurora.lavanda.withValues(alpha: 0.3),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(accesorios[evento['accesorio']]?.$1 ?? Icons.celebration, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(evento['nombre'] as String, style: texto.titleMedium),
                    Text(evento['mensaje'] as String),
                    const SizedBox(height: 4),
                    Text(
                      '${evento['accesorio_nombre']} en la tienda hasta el ${diaYMes(evento['termina'] as String)}.',
                      style: texto.bodySmall,
                    ),
                  ],
                ),
              ),
              if (alTocar != null) const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
