import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

import '../estado/ajustes.dart';

/// Música de fondo y efectos de sonido, cada uno con su volumen en Ajustes.
/// Los audios van en assets/sonidos/ (ver LEEME.txt); si falta alguno, la app simplemente no suena.
abstract class Sonido {
  Future<void> efecto(String nombre);

  /// Enciende o apaga la música de fondo (mientras hay un minijuego abierto).
  Future<void> musica(bool sonando);
}

class SonidoReal implements Sonido {
  SonidoReal(this._ajustes) {
    _ajustes.addListener(_volumenCambio);
  }
  final Ajustes _ajustes;
  final _efectos = AudioPlayer();
  final _fondo = AudioPlayer();
  final Map<String, bool> _existe = {};
  bool _sonando = false;

  Future<bool> _hay(String ruta) async {
    final ya = _existe[ruta];
    if (ya != null) return ya;
    try {
      await rootBundle.load('assets/$ruta');
      return _existe[ruta] = true;
    } catch (_) {
      return _existe[ruta] = false;
    }
  }

  @override
  Future<void> efecto(String nombre) async {
    final v = _ajustes.volumenEfectos;
    final ruta = 'sonidos/efectos/$nombre.mp3';
    if (v <= 0 || !await _hay(ruta)) return;
    try {
      await _efectos.stop();
      await _efectos.play(AssetSource(ruta), volume: v);
    } catch (_) {}
  }

  @override
  Future<void> musica(bool sonando) async {
    _sonando = sonando;
    try {
      if (!sonando) {
        await _fondo.stop();
        return;
      }
      const ruta = 'sonidos/musica/fondo.mp3';
      if (_ajustes.volumenMusica <= 0 || !await _hay(ruta)) return;
      await _fondo.setReleaseMode(ReleaseMode.loop);
      await _fondo.play(AssetSource(ruta), volume: _ajustes.volumenMusica);
    } catch (_) {}
  }

  void _volumenCambio() {
    if (!_sonando) return;
    if (_ajustes.volumenMusica <= 0) {
      _fondo.stop().ignore();
    } else if (_fondo.state != PlayerState.playing) {
      musica(true).ignore();
    } else {
      _fondo.setVolume(_ajustes.volumenMusica).ignore();
    }
  }
}
