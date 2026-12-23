import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api.dart';
import '../../estado/sesion.dart';

/// Reloj que usan las partidas (las pruebas lo reemplazan para simular el paso del tiempo).
DateTime Function() relojPartidas = DateTime.now;

/// Mide cuánto tiempo estuvo el usuario en un juego y, al salir, lo manda al backend
/// (Soles y límite de 30 minutos, RF45 y RF46). Muestra los Soles ganados y los logros nuevos.
class RegistroPartida extends StatefulWidget {
  const RegistroPartida({super.key, required this.juego, required this.child, this.minimoSegundos = 10});
  final String juego;
  final Widget child;
  final int minimoSegundos;

  @override
  State<RegistroPartida> createState() => _RegistroPartidaState();
}

class _RegistroPartidaState extends State<RegistroPartida> {
  final _inicio = relojPartidas();
  late final Api _api;
  late final ScaffoldMessengerState _avisos;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _api = context.read<Sesion>().api;
    _avisos = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    final segundos = relojPartidas().difference(_inicio).inSeconds;
    if (segundos >= widget.minimoSegundos) {
      enviarPartida(_api, _avisos, widget.juego, segundos);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> enviarPartida(Api api, ScaffoldMessengerState avisos, String juego, int segundos) async {
  try {
    final r = await api.post('/juegos/partidas', {
      'juego': juego,
      'segundos': segundos.clamp(1, 3600),
    }) as Map<String, dynamic>;
    final logros = (r['logros_nuevos'] as List).cast<Map<String, dynamic>>();
    final texto = StringBuffer(r['mensaje'] as String);
    for (final l in logros) {
      texto.write('\nNuevo logro: ${l['nombre']} (+${l['premio_soles']} Soles)');
    }
    avisos
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto.toString())));
  } on ApiError catch (e) {
    avisos
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.mensaje)));
  } catch (_) {
    // sin conexión: no pasa nada, solo no se cuentan los Soles de esta partida
  }
}
