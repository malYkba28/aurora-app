import 'package:aurora/servicios/sonido.dart';
import 'package:aurora/servicios/voz.dart';
import 'package:aurora/servicios/recordatorios.dart';
import 'package:aurora/widgets/lanzador.dart';
import 'package:aurora/widgets/ubicador.dart';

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
      'tutor_registrado': paso != 'datos_tutor',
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


class UbicadorFalso extends Ubicador {
  const UbicadorFalso([this.ubicacion]);
  final Ubicacion? ubicacion;
  @override
  Future<Ubicacion?> obtener({Duration limite = const Duration(seconds: 8)}) async => ubicacion;
}

const tepic = Ubicacion(21.504167, -104.894722, 12);

class RecordatoriosFalsos implements Recordatorios {
  RecordatoriosFalsos({this.disponible = true, this.permiso = true});
  @override
  final bool disponible;
  bool permiso;
  Hora? programado;
  int cancelaciones = 0;

  @override
  Future<bool> programar(Hora hora) async {
    if (!permiso) return false;
    programado = hora;
    return true;
  }

  @override
  Future<void> cancelar() async {
    programado = null;
    cancelaciones++;
  }

  int permisosPedidos = 0;
  final Map<String, List<int>> citas = {};

  @override
  Future<bool> pedirPermiso() async {
    permisosPedidos++;
    return permiso;
  }

  @override
  Future<void> sincronizarCitas(String grupo, List<AvisoCita> lista) async =>
      citas[grupo] = [for (final c in lista) c.id];
}

class VozFalsa implements Voz {
  VozFalsa({this.permiteDictado = true, this.leer = false});
  final bool permiteDictado;
  bool leer;
  final List<(String, bool)> dicho = [];
  int calladas = 0;
  void Function(String)? alOir;
  void Function()? alTerminar;

  @override
  Future<void> hablar(String texto, {bool tranquilo = false}) async => dicho.add((texto, tranquilo));
  @override
  Future<void> callar() async => calladas++;
  @override
  Future<bool> dictar({required void Function(String texto) alOir, required void Function() alTerminar}) async {
    if (!permiteDictado) return false;
    this.alOir = alOir;
    this.alTerminar = alTerminar;
    return true;
  }

  @override
  Future<void> dejarDeDictar() async => alTerminar?.call();
  @override
  Future<bool> leerEnVozAlta() async => leer;
  @override
  Future<void> guardarLeerEnVozAlta(bool si) async => leer = si;
}

class SonidoFalso implements Sonido {
  final List<String> efectos = [];
  final List<bool> musicas = [];
  @override
  Future<void> efecto(String nombre) async => efectos.add(nombre);
  @override
  Future<void> musica(bool sonando) async => musicas.add(sonando);
}
