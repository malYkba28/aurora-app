import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../api/almacen_tokens.dart';

/// Voz de Rayito con la voz que ya trae el celular (RF42, RF51) y dictado por voz.
/// No usa servicios en la nube de Aurora: lo hace el sistema del celular.
abstract class Voz {
  /// Lee [texto] en voz alta. Con [tranquilo] habla más lento y grave (RF52).
  Future<void> hablar(String texto, {bool tranquilo = false});
  Future<void> callar();

  /// Empieza a escuchar. Llama a [alOir] con lo reconocido hasta ahora y [alTerminar] al acabar.
  /// Devuelve false si el celular no permite el dictado (sin permiso o sin servicio).
  Future<bool> dictar({required void Function(String texto) alOir, required void Function() alTerminar});
  Future<void> dejarDeDictar();

  /// Preferencia del usuario: que Rayito lea sus respuestas en voz alta.
  Future<bool> leerEnVozAlta();
  Future<void> guardarLeerEnVozAlta(bool si);
}

/// Quita lo que no se debe leer en voz alta (asteriscos de formato, ligas, emojis).
String textoParaVoz(String texto) => texto
    .replaceAll(RegExp(r'https?://\S+'), '')
    .replaceAll(RegExp(r'[*_#`>]'), '')
    .replaceAll(RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}]', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class VozDelCelular implements Voz {
  VozDelCelular(this._almacen);
  final AlmacenTokens _almacen;
  static const _clave = 'voz_rayito';
  final _tts = FlutterTts();
  final _stt = SpeechToText();
  bool _ttsListo = false;
  void Function()? _alTerminar;

  @override
  Future<void> hablar(String texto, {bool tranquilo = false}) async {
    final t = textoParaVoz(texto);
    if (t.isEmpty) return;
    try {
      if (!_ttsListo) {
        await _tts.setLanguage('es-MX');
        _ttsListo = true;
      }
      await _tts.stop();
      await _tts.setSpeechRate(tranquilo ? 0.42 : 0.5);
      await _tts.setPitch(tranquilo ? 0.95 : 1.1);
      await _tts.speak(t);
    } catch (_) {
      // Si el celular no tiene voz en español, Rayito solo escribe.
    }
  }

  @override
  Future<void> callar() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  @override
  Future<bool> dictar({required void Function(String texto) alOir, required void Function() alTerminar}) async {
    try {
      _alTerminar = alTerminar;
      final ok = await _stt.initialize(
        onStatus: (s) {
          if (s == 'done' || s == 'notListening') _alTerminar?.call();
        },
        onError: (_) => _alTerminar?.call(),
      );
      if (!ok) return false;
      await callar();
      await _stt.listen(
        onResult: (r) => alOir(r.recognizedWords),
        listenOptions: SpeechListenOptions(
          localeId: 'es_MX',
          partialResults: true,
          listenFor: const Duration(minutes: 1),
          pauseFor: const Duration(seconds: 4),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> dejarDeDictar() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }

  @override
  Future<bool> leerEnVozAlta() async => await _almacen.leer(_clave) == 'si';

  @override
  Future<void> guardarLeerEnVozAlta(bool si) => _almacen.escribir(_clave, si ? 'si' : 'no');
}
