import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Rayito, el personaje oficial: un sol sonriente (versión 2D de la etapa 1, diseño propio).
class Rayito extends StatefulWidget {
  const Rayito({super.key, this.tamano = 120, this.animado = true});
  final double tamano;
  final bool animado;

  @override
  State<Rayito> createState() => _RayitoState();
}

class _RayitoState extends State<Rayito> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "Respira" suavemente, salvo que el usuario pida menos movimiento (Ajustes o el sistema).
    if (widget.animado && !MediaQuery.disableAnimationsOf(context)) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Rayito, el sol de Aurora',
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          size: Size.square(widget.tamano),
          painter: _SolPainter(1 + 0.04 * Curves.easeInOut.transform(_c.value)),
        ),
      ),
    );
  }
}

class _SolPainter extends CustomPainter {
  _SolPainter(this.escala);
  final double escala;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.28 * escala;

    final rayo = Paint()
      ..color = ColoresAurora.sol
      ..strokeWidth = size.width * 0.06
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 10; i++) {
      final a = i * math.pi / 5;
      final ini = c + Offset(math.cos(a), math.sin(a)) * (r * 1.25);
      final fin = c + Offset(math.cos(a), math.sin(a)) * (r * 1.65);
      canvas.drawLine(ini, fin, rayo);
    }

    canvas.drawCircle(c, r, Paint()..color = ColoresAurora.sol);
    canvas.drawCircle(c, r * 0.82, Paint()..color = const Color(0xFFFFE08F));

    final ojo = Paint()..color = ColoresAurora.noche;
    canvas.drawCircle(c + Offset(-r * 0.33, -r * 0.12), r * 0.09, ojo);
    canvas.drawCircle(c + Offset(r * 0.33, -r * 0.12), r * 0.09, ojo);

    final mejilla = Paint()..color = ColoresAurora.durazno.withValues(alpha: 0.6);
    canvas.drawCircle(c + Offset(-r * 0.52, r * 0.15), r * 0.11, mejilla);
    canvas.drawCircle(c + Offset(r * 0.52, r * 0.15), r * 0.11, mejilla);

    final boca = Paint()
      ..color = ColoresAurora.noche
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.08
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCenter(center: c + Offset(0, r * 0.12), width: r * 0.6, height: r * 0.45),
        0.2, math.pi - 0.4, false, boca);
  }

  @override
  bool shouldRepaint(_SolPainter old) => old.escala != escala;
}
