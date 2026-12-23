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

/// Fecha que el backend ya manda en hora de Nayarit ("inicio_local"): se usa tal cual, sin convertir.
DateTime fechaNayarit(String texto) => DateTime.parse(texto.replaceAll('Z', ''));

/// "lunes 4 de enero"
String diaLargo(DateTime f) {
  const dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
  const meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre',
    'noviembre', 'diciembre'];
  return '${dias[f.weekday - 1]} ${f.day} de ${meses[f.month - 1]}';
}

/// "6 de enero", para fechas sin hora ("2027-01-06").
String diaYMes(String fecha) {
  const meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre',
    'noviembre', 'diciembre'];
  final f = DateTime.parse(fecha);
  return '${f.day} de ${meses[f.month - 1]}';
}
