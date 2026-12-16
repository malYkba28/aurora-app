import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdatos;
import 'package:timezone/timezone.dart' as tz;

/// Hora del recordatorio (sin depender de Material).
class Hora {
  const Hora(this.hora, this.minuto);
  final int hora;
  final int minuto;

  static Hora? leer(String? texto) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(texto ?? '');
    if (m == null) return null;
    final h = int.parse(m[1]!), mi = int.parse(m[2]!);
    return (h < 24 && mi < 60) ? Hora(h, mi) : null;
  }

  @override
  String toString() => '${hora.toString().padLeft(2, '0')}:${minuto.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) => other is Hora && other.hora == hora && other.minuto == minuto;
  @override
  int get hashCode => Object.hash(hora, minuto);
}

/// Siguiente vez que toca la hora [h] a partir de [ahora] (hoy si aún no pasa, si no mañana).
DateTime siguienteVez(Hora h, DateTime ahora) {
  final hoy = DateTime(ahora.year, ahora.month, ahora.day, h.hora, h.minuto);
  return hoy.isAfter(ahora) ? hoy : hoy.add(const Duration(days: 1));
}

/// Recordatorio diario para registrar el ánimo (RF20). Se puede reemplazar en las pruebas.
abstract class Recordatorios {
  /// Solo en Android e iOS: en la web la notificación no llega con la página cerrada.
  bool get disponible;

  /// Pide permiso y programa la notificación diaria. Devuelve false si el usuario no dio permiso.
  Future<bool> programar(Hora hora);

  Future<void> cancelar();
}

class RecordatoriosLocales implements Recordatorios {
  static const _id = 1;
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _listo = false;

  @override
  bool get disponible =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _iniciar() async {
    if (_listo) return;
    tzdatos.initializeTimeZones();
    try {
      final zona = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zona.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Mazatlan')); // Nayarit
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _listo = true;
  }

  Future<bool> _permiso() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return await ios.requestPermissions(alert: true, badge: false, sound: true) ?? false;
    return false;
  }

  @override
  Future<bool> programar(Hora hora) async {
    if (!disponible) return false;
    await _iniciar();
    if (!await _permiso()) return false;
    final cuando = siguienteVez(hora, DateTime.now());
    await _plugin.zonedSchedule(
      id: _id,
      title: '¿Cómo te sientes hoy?',
      body: 'Rayito quiere saber de ti. Registra tu ánimo con una carita.',
      scheduledDate: tz.TZDateTime(tz.local, cuando.year, cuando.month, cuando.day, hora.hora, hora.minuto),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'recordatorio_animo',
          'Recordatorio de ánimo',
          channelDescription: 'Un aviso al día para registrar cómo te sientes',
        ),
        iOS: DarwinNotificationDetails(),
      ),
      // inexacto: no necesita el permiso de alarmas exactas; puede llegar unos minutos tarde
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time, // se repite cada día a esa hora
    );
    return true;
  }

  @override
  Future<void> cancelar() async {
    if (!disponible) return;
    await _iniciar();
    await _plugin.cancel(id: _id);
  }
}
