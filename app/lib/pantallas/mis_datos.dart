import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../widgets/comunes.dart';

const seccionesDatos = {
  'cuenta': 'Tu cuenta',
  'tutor': 'Tu tutor',
  'avatar': 'Tu avatar',
  'contactos_de_confianza': 'Contactos de confianza',
  'animo': 'Registros de ánimo',
  'cuestionarios': 'Cuestionarios',
  'conversaciones_con_rayito': 'Conversaciones con Rayito',
  'alertas': 'Alertas de emergencia',
  'psicologos': 'Psicólogos',
  'citas': 'Citas',
  'calificaciones': 'Calificaciones',
  'mensajes_con_psicologo': 'Mensajes con tu psicólogo',
  'perfil_de_psicologo': 'Tu perfil de psicólogo',
  'soles': 'Movimientos de Soles',
  'partidas': 'Partidas',
  'logros': 'Logros',
  'accesorios': 'Accesorios',
  'gratitud': 'Frasco de gratitud',
  'uso_diario': 'Uso diario',
  'avisos': 'Avisos',
  'soporte': 'Mensajes a soporte',
  'quien_vio_tus_datos': 'Quién vio tus datos',
};

/// Mis datos: ver y copiar todo lo que Aurora guarda sobre ti (derecho de acceso).
class MisDatosPantalla extends StatefulWidget {
  const MisDatosPantalla({super.key});

  @override
  State<MisDatosPantalla> createState() => _MisDatosPantallaState();
}

class _MisDatosPantallaState extends State<MisDatosPantalla> {
  Map<String, dynamic>? _datos;
  bool _cargando = false;

  Future<void> _preparar() async {
    setState(() => _cargando = true);
    try {
      final d = await context.read<Sesion>().api.get('/cuenta/mis-datos') as Map<String, dynamic>;
      if (mounted) setState(() => _datos = d);
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: const JsonEncoder.withIndent('  ').convert(_datos)));
    if (mounted) avisar(context, 'Copiado. Pégalo en un lugar seguro: contiene tus conversaciones.');
  }

  String _cuantos(Object? v) => switch (v) {
    null => 'Nada guardado',
    List l when l.isEmpty => 'Nada guardado',
    List l => '${l.length}',
    _ => 'Sí',
  };

  @override
  Widget build(BuildContext context) {
    final d = _datos;
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Mis datos')),
      body: Centrado(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Puedes ver todo lo que Aurora guarda sobre ti: tu cuenta, tu ánimo, tus conversaciones con Rayito, '
              'tus citas y quién ha consultado tus datos. No incluye tu contraseña ni las notas de sesión de tu '
              'psicólogo.',
            ),
            const SizedBox(height: 12),
            if (d == null)
              FilledButton.icon(
                key: const Key('mis_datos_preparar'),
                onPressed: _cargando ? null : _preparar,
                icon: _cargando
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.folder_open),
                label: const Text('Ver mis datos'),
              )
            else ...[
              Card(
                child: Column(
                  children: [
                    for (final e in seccionesDatos.entries)
                      if (d.containsKey(e.key))
                        ListTile(dense: true, title: Text(e.value), trailing: Text(_cuantos(d[e.key]))),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('mis_datos_copiar'),
                onPressed: _copiar,
                icon: const Icon(Icons.copy),
                label: const Text('Copiar todo'),
              ),
              const SizedBox(height: 8),
              Text(
                'Se copia en formato JSON, que se puede abrir con cualquier editor de texto. Guárdalo en un lugar '
                'seguro y no lo compartas: tiene información muy personal.',
                style: texto.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
