import 'package:aurora/servicios/recordatorios.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ahora = DateTime(2026, 12, 23, 10, 0);

  test('avisa un día antes y una hora antes, sin decir con quién', () {
    final a = avisosDeCita('paciente', AvisoCita(7, DateTime(2026, 12, 26, 9, 0)), ahora);
    expect(a.map((x) => x.id), [100014, 100015]);
    expect(a[0].cuando, DateTime(2026, 12, 25, 9, 0));
    expect(a[0].cuerpo, 'Mañana a las 09:00 tienes una cita en Aurora.');
    expect(a[1].cuando, DateTime(2026, 12, 26, 8, 0));
    expect(a[1].cuerpo, 'Tu cita en Aurora es a las 09:00.');
  });

  test('si la cita es en menos de un día solo queda el aviso de una hora antes', () {
    final a = avisosDeCita('psicologo', AvisoCita(7, DateTime(2026, 12, 23, 18, 0)), ahora);
    expect(a.single.id, 200015);
    expect(avisosDeCita('psicologo', AvisoCita(7, DateTime(2026, 12, 23, 10, 30)), ahora), isEmpty);
  });
}
