import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../config.dart';
import '../estado/sesion.dart';
import '../servicios/voz.dart';
import '../tema.dart';
import '../util/fechas.dart';
import '../widgets/boton_emergencia.dart';
import '../widgets/comunes.dart';
import '../widgets/lanzador.dart';
import '../widgets/rayito.dart';
import 'emergencia.dart';
import 'juegos.dart';
import 'mensajes/chats_psicologo.dart';

/// Un elemento de la conversación: mensaje o tarjeta de ayuda.
class _Item {
  _Item.mensaje(this.emisor, this.texto, this.fecha, {this.enviando = false, this.id, this.tranquilo = false})
    : acciones = null;
  _Item.ayuda(this.acciones)
    : id = null,
      emisor = 'ayuda',
      texto = '',
      fecha = null,
      enviando = false,
      tranquilo = false;

  final int? id; // id del mensaje en el backend
  final String emisor; // usuario | rayito | ayuda
  final String texto;
  final DateTime? fecha;
  final Map<String, dynamic>? acciones;
  final bool tranquilo; // Rayito detectó que el usuario está mal: habla más calmado (RF52)
  bool enviando;
  bool fallo = false;
}

/// Chat con Rayito (RF08, RF09, RF43).
class ChatPantalla extends StatefulWidget {
  const ChatPantalla({super.key});

  @override
  State<ChatPantalla> createState() => _ChatPantallaState();
}

class _ChatPantallaState extends State<ChatPantalla> {
  final _entrada = TextEditingController();
  final _foco = FocusNode();
  final _scroll = ScrollController();
  final List<_Item> _items = [];
  int? _conversacion;
  bool _cargando = true;
  bool _enviando = false;
  int? _restantes;
  String? _error;
  late final Voz _voz;
  bool _leerVoz = false;
  bool _dictando = false;

  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _voz = context.read<Voz>();
    _voz.leerEnVozAlta().then((si) {
      if (mounted) setState(() => _leerVoz = si);
    });
    _cargar();
  }

  @override
  void dispose() {
    _voz.callar();
    if (_dictando) _voz.dejarDeDictar();
    _entrada.dispose();
    _foco.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cargar([int? conversacionId]) async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final convs = (await _s.api.get('/chat/conversaciones') as List).cast<Map<String, dynamic>>();
      final uso = await _s.api.get('/cuenta/uso') as Map<String, dynamic>;
      _restantes = uso['mensajes_restantes'] as int?;
      _items.clear();
      _conversacion = null;
      if (convs.isNotEmpty) {
        _conversacion = conversacionId ?? convs.first['id'] as int;
        final msgs = (await _s.api.get('/chat/conversaciones/$_conversacion/mensajes') as List)
            .cast<Map<String, dynamic>>();
        for (final m in msgs) {
          _items.add(
            _Item.mensaje(
              m['emisor'] as String,
              m['texto'] as String,
              fechaLocal(m['creado_en'] as String),
              id: m['id'] as int,
            ),
          );
        }
      }
    } on ApiError catch (e) {
      _error = e.mensaje;
    } finally {
      if (mounted) setState(() => _cargando = false);
      _bajar();
    }
  }

  Future<void> _nuevaConversacion() async {
    try {
      final c = await _s.api.post('/chat/conversaciones') as Map<String, dynamic>;
      setState(() {
        _conversacion = c['id'] as int;
        _items.clear();
      });
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _cambiarVoz() async {
    final si = !_leerVoz;
    setState(() => _leerVoz = si);
    if (!si) await _voz.callar();
    await _voz.guardarLeerEnVozAlta(si);
  }

  Future<void> _dictar() async {
    if (_dictando) {
      await _voz.dejarDeDictar();
      if (mounted) setState(() => _dictando = false);
      return;
    }
    final previo = _entrada.text.trim();
    final ok = await _voz.dictar(
      alOir: (t) {
        if (!mounted) return;
        final nuevo = previo.isEmpty ? t : '$previo $t';
        _entrada.value = TextEditingValue(
          text: nuevo,
          selection: TextSelection.collapsed(offset: nuevo.length),
        );
      },
      alTerminar: () {
        if (mounted) setState(() => _dictando = false);
      },
    );
    if (!mounted) return;
    if (ok) {
      setState(() => _dictando = true);
    } else {
      avisar(context, 'No se pudo usar el micrófono. Revisa el permiso en los ajustes del celular.');
    }
  }

  Future<void> _enviar() async {
    final texto = _entrada.text.trim();
    if (texto.isEmpty || _enviando) return;
    if (_dictando) {
      _dictando = false;
      _voz.dejarDeDictar();
    }
    final item = _Item.mensaje('usuario', texto, DateTime.now(), enviando: true);
    setState(() {
      _enviando = true;
      _items.add(item);
      _entrada.clear();
    });
    _foco.requestFocus(); // el campo sigue listo para el siguiente mensaje
    _bajar();
    try {
      if (_conversacion == null) {
        final c = await _s.api.post('/chat/conversaciones') as Map<String, dynamic>;
        _conversacion = c['id'] as int;
      }
      final r =
          await _s.api.post('/chat/conversaciones/$_conversacion/mensajes', {'texto': texto}) as Map<String, dynamic>;
      final resp = r['respuesta'] as Map<String, dynamic>;
      final acciones = (r['acciones'] as Map).cast<String, dynamic>();
      final tranquilo = [
        'mostrar_linea_crisis',
        'mostrar_boton_emergencia',
        'sugerir_cita',
        'preguntar_aviso_psicologo',
      ].any((k) => acciones[k] == true);
      setState(() {
        item.enviando = false;
        _restantes = r['mensajes_restantes_hoy'] as int?;
        _items.add(
          _Item.mensaje(
            'rayito',
            resp['texto'] as String,
            fechaLocal(resp['creado_en'] as String),
            id: resp['id'] as int,
            tranquilo: tranquilo,
          ),
        );
        if (acciones['mostrar_linea_crisis'] == true || acciones['mostrar_boton_emergencia'] == true) {
          _items.add(_Item.ayuda(acciones));
        }
      });
      _bajar();
      if (_leerVoz) _voz.hablar(resp['texto'] as String, tranquilo: tranquilo);
      if (acciones['preguntar_aviso_psicologo'] == true) {
        await _preguntarAviso((r['mensaje_usuario'] as Map)['id'] as int);
      }
    } catch (e) {
      setState(() {
        item
          ..enviando = false
          ..fallo = true;
      });
      if (e is ApiError && e.status == 429) _restantes = 0;
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _preguntarAviso(int mensajeId) async {
    final acepta = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Estoy aquí contigo'),
        content: const Text('¿Quieres que avisemos a un psicólogo para que te contacte?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No por ahora')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sí, avisar')),
        ],
      ),
    );
    try {
      final r =
          await _s.api.post('/chat/mensajes/$mensajeId/aviso', {'acepta': acepta ?? false}) as Map<String, dynamic>;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r['mensaje'] as String)));
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _historial() async {
    List<Map<String, dynamic>> convs;
    try {
      convs = (await _s.api.get('/chat/conversaciones') as List).cast<Map<String, dynamic>>();
    } catch (e) {
      if (mounted) mostrarError(context, e);
      return;
    }
    if (!mounted) return;
    final elegida = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: convs.isEmpty
            ? const Padding(padding: EdgeInsets.all(24), child: Text('Todavía no tienes conversaciones.'))
            : ListView(
                shrinkWrap: true,
                children: [
                  const ListTile(title: Text('Tus conversaciones')),
                  for (final c in convs)
                    ListTile(
                      leading: Icon(c['id'] == _conversacion ? Icons.chat_bubble : Icons.chat_bubble_outline),
                      title: Text('Conversación del ${fechaCorta(fechaLocal(c['iniciada_en'] as String))}'),
                      selected: c['id'] == _conversacion,
                      onTap: () => Navigator.pop(ctx, c['id'] as int),
                    ),
                ],
              ),
      ),
    );
    if (elegida != null && elegida != _conversacion) await _cargar(elegida);
  }

  Future<void> _reportar(_Item it) async {
    const motivos = {
      'no_ayudo': 'No me ayudó',
      'incorrecta': 'Dijo algo incorrecto',
      'riesgosa': 'Dijo algo que me hizo sentir mal o en riesgo',
      'otra': 'Otra razón',
    };
    final motivo = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Reportar esta respuesta'),
              subtitle: Text('Nos ayuda a revisar y mejorar a Rayito.'),
            ),
            for (final m in motivos.entries) ListTile(title: Text(m.value), onTap: () => Navigator.pop(ctx, m.key)),
          ],
        ),
      ),
    );
    if (motivo == null) return;
    try {
      final r = await _s.api.post('/chat/mensajes/${it.id}/reporte', {'motivo': motivo}) as Map<String, dynamic>;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r['mensaje'] as String)));
      }
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  void _bajar() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                // Con letra grande se oculta la carita para que quepan los botones.
                if (MediaQuery.textScalerOf(context).scale(10) <= 11.2) ...[
                  const Rayito(tamano: 36, animado: false),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Rayito',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (_restantes != null)
                        Text(
                          'Quedan $_restantes',
                          key: const Key('chat_restantes'),
                          semanticsLabel: 'Te quedan $_restantes mensajes hoy',
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('chat_voz'),
                  visualDensity: VisualDensity.compact,
                  tooltip: _leerVoz ? 'Rayito habla en voz alta' : 'Rayito solo escribe',
                  onPressed: _cambiarVoz,
                  icon: Icon(_leerVoz ? Icons.volume_up_outlined : Icons.volume_off_outlined),
                ),
                IconButton(
                  tooltip: 'Chat con tu psicólogo',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const ChatsPsicologoPantalla())),
                  icon: const Icon(Icons.forum_outlined),
                ),
                PopupMenuButton<String>(
                  key: const Key('chat_mas'),
                  tooltip: 'Más opciones',
                  style: IconButton.styleFrom(visualDensity: VisualDensity.compact),
                  enabled: !_enviando,
                  onSelected: (v) => v == 'historial' ? _historial() : _nuevaConversacion(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'nueva',
                      child: ListTile(
                        leading: Icon(Icons.add_comment_outlined),
                        title: Text('Nueva conversación'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'historial',
                      child: ListTile(leading: Icon(Icons.history), title: Text('Conversaciones anteriores')),
                    ),
                  ],
                ),
                const BotonEmergencia(compacto: true),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(child: _lista()),
        if (_restantes == 0)
          Material(
            key: const Key('chat_limite'),
            color: ColoresAurora.lavanda.withValues(alpha: 0.25),
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.air),
              title: const Text('Llegaste a los mensajes de hoy. Los ejercicios de relajación siguen disponibles.'),
              trailing: TextButton(onPressed: () => abrirRespiracion(context), child: const Text('Respirar')),
            ),
          ),
        _barraEntrada(),
      ],
    );
  }

  Widget _lista() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _cargar, child: const Text('Intentar de nuevo')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Rayito(tamano: 110),
              const SizedBox(height: 12),
              Text(
                'Hola, ${context.read<Sesion>().nombreCorto}. ¿Cómo te fue hoy? Cuéntame lo que quieras.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  ActionChip(
                    label: const Text('Quiero desahogarme'),
                    onPressed: () {
                      _entrada.text = 'Quiero desahogarme';
                      _enviar();
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.air, size: 18),
                    label: const Text('Necesito calmarme'),
                    onPressed: () => abrirRespiracion(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      itemCount: _items.length,
      itemBuilder: (_, i) {
        final it = _items[i];
        if (it.emisor == 'ayuda') return _TarjetaAyuda(acciones: it.acciones!);
        final deRayito = it.emisor == 'rayito';
        return _Burbuja(
          item: it,
          alReportar: deRayito && it.id != null ? () => _reportar(it) : null,
          alEscuchar: deRayito ? () => _voz.hablar(it.texto, tranquilo: it.tranquilo) : null,
        );
      },
    );
  }

  Widget _barraEntrada() {
    final sinMensajes = _restantes == 0;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('chat_entrada'),
                controller: _entrada,
                focusNode: _foco,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _enviar(),
                decoration: InputDecoration(
                  hintText: sinMensajes ? 'Llegaste al límite de hoy' : 'Escríbele a Rayito…',
                  isDense: true,
                ),
              ),
            ),
            IconButton(
              key: const Key('chat_dictar'),
              tooltip: _dictando ? 'Dejar de dictar' : 'Dictar por voz',
              onPressed: _enviando ? null : _dictar,
              color: _dictando ? ColoresAurora.emergencia : null,
              icon: Icon(_dictando ? Icons.stop_circle_outlined : Icons.mic_none),
            ),
            IconButton.filled(
              key: const Key('chat_enviar'),
              tooltip: 'Enviar',
              onPressed: _enviando ? null : _enviar,
              icon: const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _Burbuja extends StatelessWidget {
  const _Burbuja({required this.item, this.alReportar, this.alEscuchar});
  final _Item item;
  final VoidCallback? alReportar;
  final VoidCallback? alEscuchar;

  @override
  Widget build(BuildContext context) {
    final mio = item.emisor == 'usuario';
    final ancho = MediaQuery.sizeOf(context).width * 0.78;
    return Align(
      alignment: mio ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: ancho),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: mio
              ? ColoresAurora.durazno.withValues(alpha: 0.35)
              : Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mio ? 16 : 4),
            bottomRight: Radius.circular(mio ? 4 : 16),
          ),
          border: Border.all(color: ColoresAurora.lavanda.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: mio ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            SelectableText(item.texto),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (alEscuchar != null)
                  InkWell(
                    onTap: alEscuchar,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        Icons.volume_up_outlined,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        semanticLabel: 'Escuchar respuesta',
                      ),
                    ),
                  ),
                if (alReportar != null)
                  InkWell(
                    onTap: alReportar,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(
                        Icons.outlined_flag,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        semanticLabel: 'Reportar respuesta',
                      ),
                    ),
                  ),
                Text(
                  item.enviando
                      ? 'Enviando…'
                      : item.fallo
                      ? 'No se envió'
                      : (item.fecha != null ? hora(item.fecha!) : ''),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: item.fallo ? ColoresAurora.emergencia : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Recursos de ayuda que el backend pide mostrar cuando detecta riesgo.
class _TarjetaAyuda extends StatelessWidget {
  const _TarjetaAyuda({required this.acciones});
  final Map<String, dynamic> acciones;

  @override
  Widget build(BuildContext context) {
    final linea = (acciones['linea_crisis'] as Map?)?.cast<String, dynamic>();
    final telefono = (linea?['telefono'] as String?) ?? telefonoEmergencias;
    final nombre = linea?['telefono'] != null ? (linea?['nombre'] as String? ?? 'Línea de crisis') : 'Emergencias';
    final urgente = acciones['mostrar_boton_emergencia'] == true;
    return Card(
      key: const Key('chat_ayuda'),
      color: urgente ? ColoresAurora.emergencia.withValues(alpha: 0.12) : ColoresAurora.lavanda.withValues(alpha: 0.2),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              urgente ? 'Tu seguridad es lo más importante' : 'No tienes que pasar por esto solo o sola',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text('Puedes hablar ahora con $nombre ($telefono).'),
            if (acciones['sugerir_cita'] == true) ...[
              const SizedBox(height: 4),
              const Text('También te recomendamos platicar con un psicólogo.'),
            ],
            const SizedBox(height: 12),
            if (urgente)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: ColoresAurora.emergencia),
                onPressed: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const EmergenciaPantalla(), fullscreenDialog: true)),
                icon: const Icon(Icons.sos_rounded),
                label: const Text('Pedir ayuda ahora'),
              )
            else
              OutlinedButton.icon(
                onPressed: () => context.read<Lanzador>().llamar(telefono),
                icon: const Icon(Icons.call),
                label: Text('Llamar a $nombre'),
              ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => abrirRespiracion(context),
              icon: const Icon(Icons.air),
              label: const Text('Respirar juntos un momento'),
            ),
          ],
        ),
      ),
    );
  }
}
