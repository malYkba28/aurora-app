import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import '../util/fechas.dart';
import 'caritas.dart';

/// Promedio de ánimo por día de los últimos [dias] días (null si ese día no hubo registro).
List<double?> promediosPorDia(List<Map<String, dynamic>> registros, DateTime hoy, {int dias = 14}) {
  final inicio = DateTime(hoy.year, hoy.month, hoy.day).subtract(Duration(days: dias - 1));
  final sumas = List<double>.filled(dias, 0);
  final cuentas = List<int>.filled(dias, 0);
  for (final r in registros) {
    final f = fechaLocal(r['creado_en'] as String);
    final i = DateTime(f.year, f.month, f.day).difference(inicio).inDays;
    if (i < 0 || i >= dias) continue;
    sumas[i] += (r['valor'] as num).toDouble();
    cuentas[i]++;
  }
  return [for (var i = 0; i < dias; i++) cuentas[i] == 0 ? null : sumas[i] / cuentas[i]];
}

/// Posición vertical de un valor de ánimo (0 a 5) en una gráfica de alto [alto].
double alturaDe(double v, double alto) => alto * 0.96 - alto * 0.92 * (v / 5);

/// Gráfica de barras del ánimo de las últimas 2 semanas (Perfil → Mi ánimo).
class GraficaAnimo extends StatelessWidget {
  const GraficaAnimo({super.key, required this.registros, this.hoy});
  final List<Map<String, dynamic>> registros;
  final DateTime? hoy;

  @override
  Widget build(BuildContext context) {
    final dia = hoy ?? DateTime.now();
    final valores = promediosPorDia(registros, dia);
    final conDatos = valores.whereType<double>().length;
    return Semantics(
      label: 'Gráfica de tu ánimo de los últimos 14 días: registraste $conDatos días',
      child: SizedBox(
        height: 150,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 18,
              child: LayoutBuilder(
                builder: (_, c) => Stack(clipBehavior: Clip.none, children: [
                  for (final v in const [5, 3, 1])
                    Positioned(top: alturaDe(v.toDouble(), c.maxHeight) - 9, child: Carita(v, tamano: 18)),
                ]),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: CustomPaint(
                painter: _Barras(valores, daltonismo: usaDaltonismo(context)),
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Barras extends CustomPainter {
  _Barras(this.valores, {this.daltonismo = false});
  final List<double?> valores;
  final bool daltonismo;

  @override
  void paint(Canvas canvas, Size size) {
    final guia = Paint()
      ..color = ColoresAurora.lavanda.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var v = 1; v <= 5; v += 2) {
      final y = alturaDe(v.toDouble(), size.height);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guia);
    }
    final ancho = size.width / valores.length;
    for (var i = 0; i < valores.length; i++) {
      final v = valores[i];
      if (v == null) continue;
      final alto = size.height * 0.96 - alturaDe(v, size.height);
      final color = colorCarita(v.round().clamp(1, 5), daltonismo: daltonismo);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(i * ancho + ancho * 0.2, size.height * 0.96 - alto, ancho * 0.6, alto),
        const Radius.circular(4),
      );
      canvas.drawRRect(rect, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_Barras old) => old.valores != valores || old.daltonismo != daltonismo;
}
