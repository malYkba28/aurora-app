import 'package:material_ui/material_ui.dart';

import '../api/api.dart';

void mostrarError(BuildContext context, Object e) {
  final msg = e is ApiError ? e.mensaje : (e is String ? e : 'Ocurrió un error inesperado. Intenta de nuevo.');
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Caja con ancho máximo para que se vea bien en web y tabletas.
class Centrado extends StatelessWidget {
  const Centrado({super.key, required this.child, this.ancho = 480});
  final Widget child;
  final double ancho;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: ancho), child: child),
      );
}

/// Aviso breve. Reemplaza el anterior en lugar de formarse detrás de él.
void avisar(BuildContext context, String mensaje) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(mensaje)));
}
