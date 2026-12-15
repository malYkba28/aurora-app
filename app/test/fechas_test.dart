import 'package:aurora/util/fechas.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('las fechas del backend se leen como UTC', () {
    final f = fechaLocal('2026-12-15T18:30:00');
    expect(f.isUtc, isFalse);
    expect(f.toUtc(), DateTime.utc(2026, 12, 15, 18, 30));
    expect(fechaLocal('2026-12-15T18:30:00Z').toUtc(), DateTime.utc(2026, 12, 15, 18, 30));
  });

  test('fecha corta', () {
    final ahora = DateTime(2026, 12, 15, 20);
    expect(fechaCorta(DateTime(2026, 12, 15, 9, 5), ahora: ahora), 'hoy 09:05');
    expect(fechaCorta(DateTime(2026, 12, 14, 23, 0), ahora: ahora), 'ayer 23:00');
    expect(fechaCorta(DateTime(2026, 12, 7, 10), ahora: ahora), 'lun 7 dic');
  });
}
