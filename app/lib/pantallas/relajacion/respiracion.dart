import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../tema.dart';
import '../../widgets/boton_emergencia.dart';

/// Fases del ejercicio: se repiten en este orden.
/// PENDIENTE: el psicólogo del equipo valida los tiempos y los textos (RF08).
enum FaseRespiracion { inhala, sosten, exhala }

class Pauta {
  const Pauta(this.inhala, this.sosten, this.exhala);
  final int inhala;
  final int sosten;
  final int exhala;
  int get ciclo => inhala + sosten + exhala;

  /// Fase y segundos que faltan en el segundo [t] de un ciclo.
  (FaseRespiracion, int) enSegundo(int t) {
    final s = t % ciclo;
    if (s < inhala) return (FaseRespiracion.inhala, inhala - s);
    if (s < inhala + sosten) return (FaseRespiracion.sosten, inhala + sosten - s);
    return (FaseRespiracion.exhala, ciclo - s);
  }
}

const pautaAurora = Pauta(4, 2, 6);

const textosFase = {
  FaseRespiracion.inhala: 'Inhala despacio',
  FaseRespiracion.sosten: 'Sostén el aire',
  FaseRespiracion.exhala: 'Exhala suavemente',
};

/// Globo de respiración (RF18 #1). Es un ejercicio de relajación: no cuenta para el límite de juego (RF46)
/// ni para el de mensajes (RF43).
class RespiracionPantalla extends StatefulWidget {
  const RespiracionPantalla({super.key, this.pauta = pautaAurora});
  final Pauta pauta;

  @override
  State<RespiracionPantalla> createState() => _RespiracionPantallaState();
}

class _RespiracionPantallaState extends State<RespiracionPantalla> with SingleTickerProviderStateMixin {
  static const duraciones = [1, 3, 5];
  int _minutos = 1;
  Timer? _reloj;
  int _segundo = 0;
  late final AnimationController _globo = AnimationController(vsync: this, value: 0.35);

  bool get _activo => _reloj != null;
  int get _total => _minutos * 60;
  bool get _terminado => _segundo >= _total;

  @override
  void dispose() {
    _reloj?.cancel();
    _globo.dispose();
    super.dispose();
  }

  void _empezar() {
    setState(() => _segundo = 0);
    _animarFase(0);
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _segundo++);
      if (_terminado) {
        _detener();
        _globo.animateTo(0.35, duration: const Duration(seconds: 2));
      } else {
        _animarFase(_segundo);
      }
    });
  }

  void _animarFase(int t) {
    final p = widget.pauta;
    final s = t % p.ciclo;
    if (s == 0) _globo.animateTo(1, duration: Duration(seconds: p.inhala), curve: Curves.easeInOut);
    if (s == p.inhala + p.sosten) {
      _globo.animateTo(0.35, duration: Duration(seconds: p.exhala), curve: Curves.easeInOut);
    }
  }

  void _detener() {
    _reloj?.cancel();
    setState(() => _reloj = null);
  }

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final (fase, faltan) = widget.pauta.enSegundo(_segundo);
    final restante = (_total - _segundo).clamp(0, _total);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Globo de respiración'),
        actions: const [Padding(padding: EdgeInsets.only(right: 8), child: BotonEmergencia(compacto: true))],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Text(
                _activo
                    ? textosFase[fase]!
                    : _terminado
                        ? '¡Muy bien! ¿Cómo te sientes ahora?'
                        : 'Sigue el globo: se infla cuando inhalas y se desinfla cuando exhalas.',
                key: const Key('respiracion_fase'),
                style: texto.titleLarge,
                textAlign: TextAlign.center,
              ),
              if (_activo) Text('$faltan', style: texto.headlineMedium),
              Expanded(
                child: Center(
                  child: AnimatedBuilder(
                    animation: _globo,
                    builder: (_, _) => _Globo(escala: _globo.value),
                  ),
                ),
              ),
              if (_activo)
                Text('Quedan ${restante ~/ 60}:${(restante % 60).toString().padLeft(2, '0')}',
                    key: const Key('respiracion_restante'))
              else
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in duraciones)
                      ChoiceChip(
                        label: Text('$m min'),
                        selected: _minutos == m,
                        onSelected: (_) => setState(() {
                          _minutos = m;
                          _segundo = 0;
                        }),
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('respiracion_boton'),
                onPressed: _activo ? _detener : _empezar,
                child: Text(_activo ? 'Terminar' : (_terminado ? 'Otra vez' : 'Empezar')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Globo extends StatelessWidget {
  const _Globo({required this.escala});
  final double escala;

  @override
  Widget build(BuildContext context) {
    final lado = 260 * escala;
    return Semantics(
      label: 'Globo',
      child: Container(
        width: lado,
        height: lado,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [ColoresAurora.sol, ColoresAurora.durazno.withValues(alpha: 0.85)],
            center: const Alignment(-0.3, -0.4),
          ),
          boxShadow: [BoxShadow(color: ColoresAurora.durazno.withValues(alpha: 0.4), blurRadius: 30 * escala)],
        ),
      ),
    );
  }
}
