import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/ajustes.dart';

/// Las 5 caritas del registro de ánimo (1 muy mal … 5 muy bien), igual que el backend.
const caritas = <int, (IconData, String, Color)>{
  1: (Icons.sentiment_very_dissatisfied_rounded, 'Muy mal', Color(0xFF8E9BD8)),
  2: (Icons.sentiment_dissatisfied_rounded, 'Mal', Color(0xFFB8A9E0)),
  3: (Icons.sentiment_neutral_rounded, 'Normal', Color(0xFFF2D49B)),
  4: (Icons.sentiment_satisfied_rounded, 'Bien', Color(0xFFFFC56E)),
  5: (Icons.sentiment_very_satisfied_rounded, 'Muy bien', Color(0xFFF6A97A)),
};

/// Colores para daltonismo (paleta Okabe-Ito): de azul (mal) a naranja (bien), se distinguen con
/// cualquier tipo de daltonismo. Las caritas además cambian de forma, no solo de color.
const coloresDaltonismo = <int, Color>{
  1: Color(0xFF0072B2),
  2: Color(0xFF56B4E9),
  3: Color(0xFF999999),
  4: Color(0xFFE69F00),
  5: Color(0xFFD55E00),
};

/// ¿El usuario activó los colores para daltonismo? (false si no hay Ajustes, por ejemplo en pruebas sueltas)
bool usaDaltonismo(BuildContext context) {
  try {
    return Provider.of<Ajustes>(context).daltonismo;
  } on ProviderNotFoundException {
    return false;
  }
}

Color colorCarita(int valor, {required bool daltonismo}) =>
    daltonismo ? coloresDaltonismo[valor]! : caritas[valor]!.$3;

class Carita extends StatelessWidget {
  const Carita(this.valor, {super.key, this.tamano = 28});
  final int valor;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final c = caritas[valor]!;
    return Icon(c.$1, size: tamano, color: colorCarita(valor, daltonismo: usaDaltonismo(context)), semanticLabel: c.$2);
  }
}
