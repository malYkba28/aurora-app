import 'package:material_ui/material_ui.dart';

/// Las 5 caritas del registro de ánimo (1 muy mal … 5 muy bien), igual que el backend.
const caritas = <int, (IconData, String, Color)>{
  1: (Icons.sentiment_very_dissatisfied_rounded, 'Muy mal', Color(0xFF8E9BD8)),
  2: (Icons.sentiment_dissatisfied_rounded, 'Mal', Color(0xFFB8A9E0)),
  3: (Icons.sentiment_neutral_rounded, 'Normal', Color(0xFFF2D49B)),
  4: (Icons.sentiment_satisfied_rounded, 'Bien', Color(0xFFFFC56E)),
  5: (Icons.sentiment_very_satisfied_rounded, 'Muy bien', Color(0xFFF6A97A)),
};

class Carita extends StatelessWidget {
  const Carita(this.valor, {super.key, this.tamano = 28});
  final int valor;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final c = caritas[valor]!;
    return Icon(c.$1, size: tamano, color: c.$3, semanticLabel: c.$2);
  }
}
