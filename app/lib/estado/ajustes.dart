import 'package:flutter/foundation.dart';

import '../api/almacen_tokens.dart';

/// Ajustes de accesibilidad (RNF08). Se guardan solo en este celular.
class Ajustes extends ChangeNotifier {
  Ajustes(this._almacen);
  final AlmacenTokens _almacen;

  static final tamanosTexto = <double, String>{1.0: 'Normal', 1.15: 'Grande', 1.3: 'Enorme'};

  double _escalaTexto = 1.0;
  bool _altoContraste = false;
  bool _menosMovimiento = false;
  bool _daltonismo = false;
  String _tema = 'claro'; // claro | oscuro | sistema

  double get escalaTexto => _escalaTexto;
  bool get altoContraste => _altoContraste;
  bool get menosMovimiento => _menosMovimiento;
  bool get daltonismo => _daltonismo;
  String get tema => _tema;

  static const temas = {'claro': 'Claro', 'oscuro': 'Oscuro', 'sistema': 'Como el celular'};

  Future<void> cargar() async {
    try {
      final e = double.tryParse(await _almacen.leer('ajuste_texto') ?? '');
      _escalaTexto = tamanosTexto.containsKey(e) ? e! : 1.0;
      _altoContraste = await _almacen.leer('ajuste_contraste') == 'si';
      _menosMovimiento = await _almacen.leer('ajuste_movimiento') == 'si';
      _daltonismo = await _almacen.leer('ajuste_daltonismo') == 'si';
      final t = await _almacen.leer('ajuste_tema');
      _tema = temas.containsKey(t) ? t! : 'claro';
      notifyListeners();
    } catch (_) {
      // Si no se pueden leer, se quedan los valores normales.
    }
  }

  Future<void> cambiarEscalaTexto(double e) async {
    if (!tamanosTexto.containsKey(e)) return;
    _escalaTexto = e;
    notifyListeners();
    await _almacen.escribir('ajuste_texto', '$e');
  }

  Future<void> cambiarAltoContraste(bool si) async {
    _altoContraste = si;
    notifyListeners();
    await _almacen.escribir('ajuste_contraste', si ? 'si' : 'no');
  }

  Future<void> cambiarDaltonismo(bool si) async {
    _daltonismo = si;
    notifyListeners();
    await _almacen.escribir('ajuste_daltonismo', si ? 'si' : 'no');
  }

  Future<void> cambiarMenosMovimiento(bool si) async {
    _menosMovimiento = si;
    notifyListeners();
    await _almacen.escribir('ajuste_movimiento', si ? 'si' : 'no');
  }

  Future<void> cambiarTema(String t) async {
    if (!temas.containsKey(t)) return;
    _tema = t;
    notifyListeners();
    await _almacen.escribir('ajuste_tema', t);
  }
}
