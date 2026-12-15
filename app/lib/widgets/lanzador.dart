import 'package:url_launcher/url_launcher.dart';

/// Abre llamadas y SMS. Se puede reemplazar en las pruebas.
class Lanzador {
  const Lanzador();

  Future<bool> llamar(String telefono) => _abrir(Uri(scheme: 'tel', path: telefono));

  Future<bool> sms(List<String> telefonos, String texto) =>
      _abrir(Uri(scheme: 'sms', path: telefonos.join(','), queryParameters: {'body': texto}));

  Future<bool> _abrir(Uri uri) async {
    try {
      return await launchUrl(uri);
    } catch (_) {
      return false;
    }
  }
}
