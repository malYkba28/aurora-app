/// El backend guarda las fechas en UTC sin zona ("2026-12-15T18:30:00"). Aquí se pasan a la hora del celular.
DateTime fechaLocal(String texto) {
  final conZona = RegExp(r'(Z|[+-]\d\d:\d\d)$').hasMatch(texto);
  return DateTime.parse(conZona ? texto : '${texto}Z').toLocal();
}

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String hora(DateTime f) => '${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';

/// "hoy 14:05", "ayer 09:10" o "lun 12 dic".
String fechaCorta(DateTime f, {DateTime? ahora}) {
  final hoy = ahora ?? DateTime.now();
  final d = DateTime(f.year, f.month, f.day);
  final h = DateTime(hoy.year, hoy.month, hoy.day);
  final diff = h.difference(d).inDays;
  if (diff == 0) return 'hoy ${hora(f)}';
  if (diff == 1) return 'ayer ${hora(f)}';
  return '${_dias[f.weekday - 1]} ${f.day} ${_meses[f.month - 1]}';
}
