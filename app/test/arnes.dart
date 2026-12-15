import 'package:aurora/widgets/lanzador.dart';

/// Datos y dobles compartidos por las pruebas de pantallas.
class LanzadorFalso extends Lanzador {
  final List<String> llamadas = [];
  final List<String> mensajes = [];
  @override
  Future<bool> llamar(String telefono) async {
    llamadas.add(telefono);
    return true;
  }

  @override
  Future<bool> sms(List<String> telefonos, String texto) async {
    mensajes.add('${telefonos.join(',')}|$texto');
    return true;
  }
}

Map<String, dynamic> estado(String paso) => {
      'ine_verificada': true,
      'requerir_ine': false,
      'acepto_terminos': paso != 'aceptar_terminos',
      'cuestionario_completado': paso == 'crear_avatar' || paso == 'listo',
      'avatar_creado': paso == 'listo',
      'siguiente_paso': paso,
    };

const usuario = {
  'id': 1,
  'nombre': 'Kevin Bernal',
  'correo': 'k@x.mx',
  'telefono': null,
  'rol': 'usuario',
  'ine_verificada': true,
  'es_menor': false,
};

const linea = {'nombre': 'Línea de la Vida', 'telefono': '8009112000'};

