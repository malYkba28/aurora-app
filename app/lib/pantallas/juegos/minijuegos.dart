import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../tema.dart';
import '../../util/fechas.dart';
import '../../servicios/sonido.dart';
import '../../widgets/caritas.dart' show usaDaltonismo;
import '../../widgets/comunes.dart';
import 'registro_partida.dart';

/// Todos los juegos son tranquilos: sin tiempo límite, sin perder y sin puntajes que presionen (RF18).
Scaffold _marco(BuildContext context, String titulo, Widget cuerpo, {List<Widget> acciones = const []}) => Scaffold(
  appBar: AppBar(title: Text(titulo), actions: acciones),
  body: SafeArea(child: cuerpo),
);

// ---------------- Burbujas para reventar ----------------

class _Burbuja {
  _Burbuja(this.x, this.velocidad, this.radio, this.color, this.inicio);
  final double x, velocidad, radio;
  final Color color;
  final double inicio;
}

class BurbujasPantalla extends StatefulWidget {
  const BurbujasPantalla({super.key, this.semilla});
  final int? semilla;

  @override
  State<BurbujasPantalla> createState() => _BurbujasPantallaState();
}

class _BurbujasPantallaState extends State<BurbujasPantalla> with SingleTickerProviderStateMixin {
  late final math.Random _azar = math.Random(widget.semilla);
  late final AnimationController _reloj = AnimationController(vsync: this, duration: const Duration(days: 1))
    ..forward();
  final List<_Burbuja> _burbujas = [];
  int _reventadas = 0;
  double _ultima = -10;

  static const colores = [ColoresAurora.lavanda, ColoresAurora.durazno, ColoresAurora.sol, Color(0xFF9CC5F2)];

  double get _t => _reloj.lastElapsedDuration == null ? 0 : _reloj.lastElapsedDuration!.inMilliseconds / 1000;

  @override
  void dispose() {
    _reloj.dispose();
    super.dispose();
  }

  void _quizaNueva() {
    if (_t - _ultima > 0.7 && _burbujas.length < 12) {
      _ultima = _t;
      _burbujas.add(
        _Burbuja(
          _azar.nextDouble(),
          40 + _azar.nextDouble() * 40,
          24 + _azar.nextDouble() * 22,
          colores[_azar.nextInt(colores.length)],
          _t,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegistroPartida(
      juego: 'burbujas',
      child: _marco(
        context,
        'Burbujas',
        LayoutBuilder(
          builder: (_, c) => AnimatedBuilder(
            animation: _reloj,
            builder: (_, _) {
              _quizaNueva();
              _burbujas.removeWhere((b) => c.maxHeight - (_t - b.inicio) * b.velocidad < -b.radio * 2);
              return Stack(
                children: [
                  Positioned(
                    top: 12,
                    left: 0,
                    right: 0,
                    child: Text(
                      'Reventaste $_reventadas',
                      key: const Key('burbujas_cuenta'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  for (final b in _burbujas)
                    Positioned(
                      left: b.x * (c.maxWidth - b.radio * 2),
                      top: c.maxHeight - (_t - b.inicio) * b.velocidad,
                      child: GestureDetector(
                        onTap: () {
                          context.read<Sonido>().efecto('burbuja');
                          setState(() {
                            _burbujas.remove(b);
                            _reventadas++;
                          });
                        },
                        child: Container(
                          key: const Key('burbuja'),
                          width: b.radio * 2,
                          height: b.radio * 2,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: b.color.withValues(alpha: 0.55),
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ---------------- Memorama de emociones ----------------

const emociones = [
  ('Alegría', Icons.sentiment_very_satisfied, Color(0xFFFFC56E)),
  ('Tristeza', Icons.sentiment_dissatisfied, Color(0xFF9CC5F2)),
  ('Enojo', Icons.mood_bad, Color(0xFFF28B82)),
  ('Miedo', Icons.sentiment_neutral, Color(0xFFB8A9E0)),
  ('Calma', Icons.spa, Color(0xFF8FD3C1)),
  ('Sorpresa', Icons.auto_awesome, Color(0xFFF6A97A)),
];

class MemoramaPantalla extends StatefulWidget {
  const MemoramaPantalla({super.key, this.semilla});
  final int? semilla;

  @override
  State<MemoramaPantalla> createState() => _MemoramaPantallaState();
}

class _MemoramaPantallaState extends State<MemoramaPantalla> {
  late List<int> _cartas;
  final Set<int> _encontradas = {};
  final List<int> _volteadas = [];

  @override
  void initState() {
    super.initState();
    _barajar();
  }

  void _barajar() {
    _cartas = [
      for (var i = 0; i < emociones.length; i++) ...[i, i],
    ]..shuffle(math.Random(widget.semilla));
    _encontradas.clear();
    _volteadas.clear();
  }

  void _tocar(int i) {
    if (_encontradas.contains(i) || _volteadas.contains(i) || _volteadas.length == 2) return;
    setState(() => _volteadas.add(i));
    if (_volteadas.length == 2) {
      final (a, b) = (_volteadas[0], _volteadas[1]);
      if (_cartas[a] == _cartas[b]) {
        context.read<Sonido>().efecto('pareja');
        setState(() {
          _encontradas.addAll([a, b]);
          _volteadas.clear();
        });
      } else {
        Future.delayed(const Duration(milliseconds: 900), () {
          if (mounted) setState(_volteadas.clear);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fin = _encontradas.length == _cartas.length;
    return RegistroPartida(
      juego: 'memorama',
      child: _marco(
        context,
        'Memorama de emociones',
        Centrado(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  fin ? '¡Encontraste todas las parejas!' : 'Encuentra las parejas de emociones',
                  key: const Key('memorama_estado'),
                ),
              ),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 3,
                  padding: const EdgeInsets.all(12),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: [
                    for (var i = 0; i < _cartas.length; i++)
                      _CartaMemorama(
                        key: Key('carta_$i'),
                        emocion: emociones[_cartas[i]],
                        visible: _encontradas.contains(i) || _volteadas.contains(i),
                        onTap: () => _tocar(i),
                      ),
                  ],
                ),
              ),
              if (fin)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(onPressed: () => setState(_barajar), child: const Text('Jugar otra vez')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartaMemorama extends StatelessWidget {
  const _CartaMemorama({super.key, required this.emocion, required this.visible, required this.onTap});
  final (String, IconData, Color) emocion;
  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: visible ? emocion.$1 : 'Carta boca abajo',
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        decoration: BoxDecoration(
          color: visible ? emocion.$3.withValues(alpha: 0.35) : ColoresAurora.lavanda,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: visible
              ? Column(mainAxisSize: MainAxisSize.min, children: [Icon(emocion.$2, size: 36), Text(emocion.$1)])
              : const Icon(Icons.wb_sunny_outlined, color: Colors.white, size: 32),
        ),
      ),
    ),
  );
}

// ---------------- Rompecabezas tranquilo (deslizar fichas) ----------------

/// Mezcla haciendo movimientos válidos desde la solución: siempre tiene solución.
List<int> mezclarRompecabezas(int lado, math.Random azar, {int pasos = 120}) {
  final f = [for (var i = 1; i < lado * lado; i++) i, 0];
  var hueco = f.length - 1;
  var anterior = -1;
  for (var p = 0; p < pasos; p++) {
    final vecinos = vecinosDe(hueco, lado).where((v) => v != anterior).toList();
    final v = vecinos[azar.nextInt(vecinos.length)];
    f[hueco] = f[v];
    f[v] = 0;
    anterior = hueco;
    hueco = v;
  }
  return f;
}

List<int> vecinosDe(int i, int lado) {
  final (r, c) = (i ~/ lado, i % lado);
  return [if (r > 0) i - lado, if (r < lado - 1) i + lado, if (c > 0) i - 1, if (c < lado - 1) i + 1];
}

bool resuelto(List<int> f) => [for (var i = 1; i < f.length; i++) i, 0].join(',') == f.join(',');

class RompecabezasPantalla extends StatefulWidget {
  const RompecabezasPantalla({super.key, this.semilla});
  final int? semilla;

  @override
  State<RompecabezasPantalla> createState() => _RompecabezasPantallaState();
}

class _RompecabezasPantallaState extends State<RompecabezasPantalla> {
  static const lado = 3;
  late final math.Random _azar = math.Random(widget.semilla);
  late List<int> _f = mezclarRompecabezas(lado, _azar);
  int _movs = 0;

  void _mover(int i) {
    final hueco = _f.indexOf(0);
    if (!vecinosDe(hueco, lado).contains(i)) return;
    setState(() {
      _f[hueco] = _f[i];
      _f[i] = 0;
      _movs++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final listo = resuelto(_f);
    const tonos = [ColoresAurora.sol, ColoresAurora.durazno, ColoresAurora.lavanda];
    return RegistroPartida(
      juego: 'rompecabezas',
      child: _marco(
        context,
        'Rompecabezas',
        Centrado(
          ancho: 420,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                listo ? '¡Lo armaste en $_movs movimientos!' : 'Ordena del 1 al 8. Toca una ficha junto al hueco.',
                key: const Key('rompecabezas_estado'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              AspectRatio(
                aspectRatio: 1,
                child: GridView.count(
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: lado,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  children: [
                    for (var i = 0; i < _f.length; i++)
                      _f[i] == 0
                          ? const SizedBox.shrink()
                          : Material(
                              color: tonos[(_f[i] - 1) ~/ lado],
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                key: Key('ficha_${_f[i]}'),
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _mover(i),
                                child: Center(
                                  child: Text('${_f[i]}', style: Theme.of(context).textTheme.headlineMedium),
                                ),
                              ),
                            ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => setState(() {
                  _f = mezclarRompecabezas(lado, _azar);
                  _movs = 0;
                }),
                child: const Text('Otro'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- Mandalas para colorear ----------------

const anillosMandala = 5;
const petalosMandala = 12;

/// Qué parte del mandala está en el punto (centro en (0,0), radio máximo r). null = fuera.
(int, int)? parteEn(Offset p, double r) {
  final d = p.distance;
  if (d > r) return null;
  final anillo = math.min(anillosMandala - 1, (d / r * anillosMandala).floor());
  var ang = math.atan2(p.dy, p.dx);
  if (ang < 0) ang += 2 * math.pi;
  final petalo = (ang / (2 * math.pi) * petalosMandala).floor() % petalosMandala;
  return (anillo, anillo == 0 ? 0 : petalo);
}

class MandalasPantalla extends StatefulWidget {
  const MandalasPantalla({super.key});

  @override
  State<MandalasPantalla> createState() => _MandalasPantallaState();
}

class _MandalasPantallaState extends State<MandalasPantalla> {
  final Map<(int, int), Color> _colores = {};
  Color _pincel = ColoresAurora.durazno;
  static const paleta = <(String, Color)>[
    ('Durazno', ColoresAurora.durazno),
    ('Lavanda', ColoresAurora.lavanda),
    ('Amarillo', ColoresAurora.sol),
    ('Verde agua', Color(0xFF8FD3C1)),
    ('Azul cielo', Color(0xFF9CC5F2)),
    ('Rosa', Color(0xFFF2A0B8)),
    ('Blanco', Colors.white),
  ];

  /// Para daltonismo (Okabe-Ito): colores que no se confunden entre sí.
  static const paletaDaltonismo = <(String, Color)>[
    ('Naranja', Color(0xFFE69F00)),
    ('Celeste', Color(0xFF56B4E9)),
    ('Verde', Color(0xFF009E73)),
    ('Amarillo', Color(0xFFF0E442)),
    ('Azul', Color(0xFF0072B2)),
    ('Bermellón', Color(0xFFD55E00)),
    ('Rosa', Color(0xFFCC79A7)),
    ('Blanco', Colors.white),
  ];

  List<(String, Color)> _paleta(BuildContext context) {
    final p = usaDaltonismo(context) ? paletaDaltonismo : paleta;
    if (!p.any((x) => x.$2 == _pincel)) _pincel = p.first.$2; // al cambiar de paleta
    return p;
  }

  @override
  Widget build(BuildContext context) {
    return RegistroPartida(
      juego: 'mandalas',
      child: _marco(
        context,
        'Mandala',
        Column(
          children: [
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: LayoutBuilder(
                    builder: (_, c) {
                      final r = c.maxWidth / 2 - 8;
                      return GestureDetector(
                        key: const Key('mandala'),
                        onTapUp: (d) {
                          final parte = parteEn(d.localPosition - Offset(c.maxWidth / 2, c.maxHeight / 2), r);
                          if (parte != null) setState(() => _colores[parte] = _pincel);
                        },
                        child: CustomPaint(painter: _PintorMandala(_colores, r), size: Size.infinite),
                      );
                    },
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 10,
                children: [
                  for (final (nombre, col) in _paleta(context))
                    Tooltip(
                      message: nombre,
                      excludeFromSemantics: true,
                      child: Semantics(
                        button: true,
                        selected: _pincel == col,
                        label: 'Color $nombre',
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: () => setState(() => _pincel = col),
                          child: CircleAvatar(
                            radius: 20,
                            backgroundColor: _pincel == col ? Theme.of(context).colorScheme.onSurface : Colors.black12,
                            child: CircleAvatar(
                              radius: 16,
                              backgroundColor: col,
                              // la palomita marca el color elegido sin depender del color
                              child: _pincel == col
                                  ? Icon(Icons.check, size: 18, color: col.computeLuminance() > 0.5 ? Colors.black : Colors.white)
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Empezar de nuevo',
                    onPressed: () => setState(_colores.clear),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PintorMandala extends CustomPainter {
  _PintorMandala(this.colores, this.r);
  final Map<(int, int), Color> colores;
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final borde = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = ColoresAurora.noche.withValues(alpha: 0.6);
    final paso = 2 * math.pi / petalosMandala;
    for (var a = anillosMandala - 1; a >= 0; a--) {
      final r1 = r * (a + 1) / anillosMandala, r0 = r * a / anillosMandala;
      for (var p = 0; p < (a == 0 ? 1 : petalosMandala); p++) {
        final camino = Path();
        if (a == 0) {
          camino.addOval(Rect.fromCircle(center: c, radius: r1));
        } else {
          camino
            ..moveTo(c.dx + r0 * math.cos(p * paso), c.dy + r0 * math.sin(p * paso))
            ..arcTo(Rect.fromCircle(center: c, radius: r1), p * paso, 0, false)
            ..quadraticBezierTo(
              c.dx + r1 * 1.08 * math.cos((p + 0.5) * paso),
              c.dy + r1 * 1.08 * math.sin((p + 0.5) * paso),
              c.dx + r1 * math.cos((p + 1) * paso),
              c.dy + r1 * math.sin((p + 1) * paso),
            )
            ..arcTo(Rect.fromCircle(center: c, radius: r0), (p + 1) * paso, -paso, false)
            ..close();
        }
        canvas.drawPath(camino, Paint()..color = colores[(a, a == 0 ? 0 : p)] ?? Colors.white);
        canvas.drawPath(camino, borde);
      }
    }
  }

  @override
  bool shouldRepaint(_PintorMandala old) => true;
}

// ---------------- Jardín que crece ----------------

class JardinPantalla extends StatelessWidget {
  const JardinPantalla({super.key, required this.nivel});
  final int nivel;

  @override
  Widget build(BuildContext context) {
    return RegistroPartida(
      juego: 'jardin',
      child: _marco(
        context,
        'Mi jardín',
        Centrado(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              SizedBox(
                height: 260,
                child: CustomPaint(painter: _PintorJardin(nivel), size: Size.infinite),
              ),
              const SizedBox(height: 16),
              Text(
                nivel >= 10 ? '¡Tu jardín está en plena flor!' : 'Nivel $nivel de 10',
                key: const Key('jardin_nivel'),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Tu jardín crece cada día que registras tu ánimo y cada vez que haces el globo de respiración.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PintorJardin extends CustomPainter {
  _PintorJardin(this.nivel);
  final int nivel;

  @override
  void paint(Canvas canvas, Size size) {
    final suelo = size.height * 0.85;
    canvas.drawRect(Rect.fromLTWH(0, suelo, size.width, size.height - suelo), Paint()..color = const Color(0xFFD7B98E));
    final tallo = Paint()
      ..color = const Color(0xFF5FA37A)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final plantas = 1 + nivel ~/ 3; // 1 a 4 plantas
    for (var i = 0; i < plantas; i++) {
      final x = size.width * (i + 1) / (plantas + 1);
      final alto =
          (size.height * 0.15) + (size.height * 0.55) * math.min(1.0, (nivel + 1 - i * 2) / 10).clamp(0.1, 1.0);
      final top = Offset(x, suelo - alto);
      canvas.drawLine(Offset(x, suelo), top, tallo);
      final hoja = Paint()..color = const Color(0xFF8FD3C1);
      canvas.drawOval(Rect.fromCenter(center: Offset(x - 14, suelo - alto * 0.45), width: 26, height: 12), hoja);
      canvas.drawOval(Rect.fromCenter(center: Offset(x + 14, suelo - alto * 0.6), width: 26, height: 12), hoja);
      if (nivel >= 2 + i * 2) {
        for (var p = 0; p < 6; p++) {
          final a = p * math.pi / 3;
          canvas.drawCircle(
            top + Offset(math.cos(a) * 12, math.sin(a) * 12),
            9,
            Paint()..color = [ColoresAurora.durazno, ColoresAurora.lavanda, const Color(0xFFF2A0B8)][i % 3],
          );
        }
        canvas.drawCircle(top, 8, Paint()..color = ColoresAurora.sol);
      } else {
        canvas.drawCircle(top, 6, Paint()..color = const Color(0xFF5FA37A));
      }
    }
  }

  @override
  bool shouldRepaint(_PintorJardin old) => old.nivel != nivel;
}

// ---------------- Frasco de gratitud ----------------

class GratitudPantalla extends StatefulWidget {
  const GratitudPantalla({super.key});

  @override
  State<GratitudPantalla> createState() => _GratitudPantallaState();
}

class _GratitudPantallaState extends State<GratitudPantalla> {
  final _texto = TextEditingController();
  List<Map<String, dynamic>>? _lista;
  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final l = await _s.api.get('/gratitud') as List;
      if (mounted) setState(() => _lista = l.cast<Map<String, dynamic>>());
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _agregar() async {
    final t = _texto.text.trim();
    if (t.isEmpty) return;
    try {
      await _s.api.post('/gratitud', {'texto': t});
      if (mounted) context.read<Sonido>().efecto('exito');
      _texto.clear();
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _lista;
    return RegistroPartida(
      juego: 'gratitud',
      child: _marco(
        context,
        'Frasco de gratitud',
        Centrado(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('gratitud_texto'),
                        controller: _texto,
                        maxLength: 300,
                        decoration: const InputDecoration(labelText: 'Hoy agradezco…'),
                        onSubmitted: (_) => _agregar(),
                      ),
                    ),
                    IconButton.filled(
                      key: const Key('gratitud_guardar'),
                      tooltip: 'Guardar en el frasco',
                      onPressed: _agregar,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ),
              Text(lista == null ? '' : 'Tu frasco tiene ${lista.length} ${lista.length == 1 ? 'cosa' : 'cosas'}'),
              Expanded(
                child: lista == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          for (final g in lista)
                            Card(
                              color: ColoresAurora.sol.withValues(alpha: 0.25),
                              child: ListTile(
                                leading: const Icon(Icons.favorite, color: ColoresAurora.durazno),
                                title: Text(g['texto'] as String),
                                subtitle: Text(fechaCorta(fechaLocal(g['fecha'] as String))),
                                trailing: IconButton(
                                  tooltip: 'Sacar del frasco',
                                  icon: const Icon(Icons.close),
                                  onPressed: () async {
                                    await _s.api.delete('/gratitud/${g['id']}');
                                    await _cargar();
                                  },
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
