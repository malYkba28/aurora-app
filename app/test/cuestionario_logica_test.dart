import 'package:aurora/pantallas/cuestionario.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final preguntas = [
    {'id': 1, 'es_tamizaje_riesgo': false, 'solo_si_hay_riesgo': false},
    {'id': 9, 'es_tamizaje_riesgo': true, 'solo_si_hay_riesgo': false},
    {'id': 10, 'es_tamizaje_riesgo': true, 'solo_si_hay_riesgo': false},
    {'id': 14, 'es_tamizaje_riesgo': false, 'solo_si_hay_riesgo': true},
  ];
  List<int> ids(Map<int, int> r) => preguntasVisibles(preguntas, r).map((p) => p['id'] as int).toList();

  test('la de agudeza no aparece si no hay riesgo', () {
    expect(ids({}), [1, 9, 10]);
    expect(ids({1: 3, 9: 0, 10: 0}), [1, 9, 10]);
  });

  test('la de agudeza aparece si alguna de riesgo es distinta de 0', () {
    expect(ids({9: 1}), [1, 9, 10, 14]);
    expect(ids({10: 1}), [1, 9, 10, 14]);
  });
}
