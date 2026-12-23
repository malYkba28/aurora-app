import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../estado/sesion.dart';
import '../../tema.dart';
import '../../util/fechas.dart';
import '../../widgets/comunes.dart';

/// Chats entre paciente y psicólogo (RF29). Solo se abren si los dos aceptan.
class ChatsPsicologoPantalla extends StatefulWidget {
  const ChatsPsicologoPantalla({super.key});

  @override
  State<ChatsPsicologoPantalla> createState() => _ChatsPsicologoPantallaState();
}

class _ChatsPsicologoPantallaState extends State<ChatsPsicologoPantalla> {
  List<Map<String, dynamic>>? _chats;
  Sesion get _s => context.read<Sesion>();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = await _s.api.get('/chats-psicologo') as List;
      if (mounted) setState(() => _chats = l.cast<Map<String, dynamic>>());
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _aceptar(Map<String, dynamic> c, bool acepto) async {
    try {
      await _s.api.put('/chats-psicologo/${c['relacion_id']}/aceptar', {'acepto': acepto});
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  Future<void> _permisoRayito(Map<String, dynamic> c, bool chats) async {
    try {
      await _s.api.put('/chats-psicologo/${c['relacion_id']}/permiso-rayito', {'chats': chats});
      if (mounted) {
        avisar(
          context,
          chats
              ? '${c['con']} podrá leer tus chats con Rayito de los últimos 30 días.'
              : 'Tus chats con Rayito ya no se comparten.',
        );
      }
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chats = _chats;
    return Scaffold(
      appBar: AppBar(title: const Text('Chat con psicólogo')),
      body: chats == null
          ? const Center(child: CircularProgressIndicator())
          : chats.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Cuando tengas un psicólogo en Aurora (o pacientes, si eres psicólogo), '
                  'aquí podrán platicar.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _cargar,
              child: Centrado(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [for (final c in chats) _tarjeta(context, c)],
                ),
              ),
            ),
    );
  }

  Widget _tarjeta(BuildContext context, Map<String, dynamic> c) {
    final soyPaciente = c['papel'] == 'paciente';
    final activo = c['activo'] == true;
    final sinLeer = c['sin_leer'] as int;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: soyPaciente ? ColoresAurora.lavanda : ColoresAurora.sol,
                child: Icon(soyPaciente ? Icons.psychology_alt_outlined : Icons.person_outline),
              ),
              title: Text(c['con'] as String),
              subtitle: Text(
                activo
                    ? (c['ultimo'] as String? ?? 'Escribe el primer mensaje')
                    : c['yo_acepte'] == true
                    ? 'Esperando a que ${c['con']} acepte el chat'
                    : c['otro_acepto'] == true
                    ? '${c['con']} quiere abrir el chat'
                    : 'El chat está cerrado',
              ),
              trailing: sinLeer > 0
                  ? Badge(label: Text('$sinLeer'), child: const Icon(Icons.chat_bubble_outline))
                  : activo
                  ? const Icon(Icons.chevron_right)
                  : null,
              onTap: activo
                  ? () async {
                      await Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => ConversacionPsicologoPantalla(chat: c)));
                      await _cargar();
                    }
                  : null,
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                if (c['yo_acepte'] != true)
                  TextButton(onPressed: () => _aceptar(c, true), child: const Text('Abrir chat'))
                else
                  TextButton(onPressed: () => _aceptar(c, false), child: const Text('Cerrar chat')),
                if (soyPaciente)
                  TextButton(
                    onPressed: () => _permisoRayito(c, c['permiso_chats'] != true),
                    child: Text(
                      c['permiso_chats'] == true ? 'Dejar de compartir chats con Rayito' : 'Compartir chats con Rayito',
                    ),
                  ),
                if (!soyPaciente && c['permiso_chats'] == true)
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatsRayitoPantalla(chat: c))),
                    child: const Text('Ver sus chats con Rayito'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ConversacionPsicologoPantalla extends StatefulWidget {
  const ConversacionPsicologoPantalla({super.key, required this.chat});
  final Map<String, dynamic> chat;

  @override
  State<ConversacionPsicologoPantalla> createState() => _ConversacionPsicologoPantallaState();
}

class _ConversacionPsicologoPantallaState extends State<ConversacionPsicologoPantalla> {
  final _entrada = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _msgs = [];
  Timer? _reloj;
  bool _enviando = false;

  Sesion get _s => context.read<Sesion>();
  String get _url => '/chats-psicologo/${widget.chat['relacion_id']}/mensajes';

  @override
  void initState() {
    super.initState();
    _cargar();
    _reloj = Timer.periodic(const Duration(seconds: 15), (_) => _cargar()); // revisa mensajes nuevos
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _entrada.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final l = (await _s.api.get(_url) as List).cast<Map<String, dynamic>>();
      if (!mounted) return;
      final nuevos = l.length != _msgs.length;
      setState(() => _msgs = l);
      if (nuevos) _bajar();
    } catch (_) {}
  }

  void _bajar() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  Future<void> _enviar() async {
    final t = _entrada.text.trim();
    if (t.isEmpty || _enviando) return;
    setState(() => _enviando = true);
    try {
      final m = await _s.api.post(_url, {'texto': t}) as Map<String, dynamic>;
      _entrada.clear();
      setState(() => _msgs = [..._msgs, m]);
      _bajar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.chat['con'] as String)),
      body: SafeArea(
        child: Column(
          children: [
            Material(
              color: ColoresAurora.lavanda.withValues(alpha: 0.2),
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'Este chat no es para emergencias: si estás en peligro usa el botón de Ayuda. '
                  'Por tu seguridad, no compartas teléfonos ni hagas pagos fuera de la app.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(12),
                itemCount: _msgs.length,
                itemBuilder: (_, i) {
                  final m = _msgs[i];
                  final mio = m['mio'] == true;
                  return Align(
                    alignment: mio ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: mio
                            ? ColoresAurora.durazno.withValues(alpha: 0.35)
                            : Theme.of(context).colorScheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: ColoresAurora.lavanda.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          SelectableText(m['texto'] as String),
                          Text(
                            fechaCorta(fechaLocal(m['fecha'] as String)),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('psi_chat_entrada'),
                      controller: _entrada,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                      decoration: const InputDecoration(hintText: 'Escribe un mensaje…', isDense: true),
                    ),
                  ),
                  IconButton.filled(
                    key: const Key('psi_chat_enviar'),
                    tooltip: 'Enviar',
                    onPressed: _enviando ? null : _enviar,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// El psicólogo lee los chats de su paciente con Rayito, solo con permiso (RF10).
class ChatsRayitoPantalla extends StatefulWidget {
  const ChatsRayitoPantalla({super.key, required this.chat});
  final Map<String, dynamic> chat;

  @override
  State<ChatsRayitoPantalla> createState() => _ChatsRayitoPantallaState();
}

class _ChatsRayitoPantallaState extends State<ChatsRayitoPantalla> {
  List<Map<String, dynamic>>? _msgs;

  @override
  void initState() {
    super.initState();
    context
        .read<Sesion>()
        .api
        .get('/chats-psicologo/${widget.chat['relacion_id']}/rayito')
        .then(
          (l) {
            if (mounted) setState(() => _msgs = (l as List).cast<Map<String, dynamic>>());
          },
          onError: (Object e) {
            if (mounted) mostrarError(context, e);
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    final msgs = _msgs;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.chat['con']} con Rayito')),
      body: msgs == null
          ? const Center(child: CircularProgressIndicator())
          : msgs.isEmpty
          ? const Center(child: Text('Sin conversaciones en los últimos 30 días.'))
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const Text('Últimos 30 días. Tu paciente puede quitar este permiso cuando quiera.'),
                for (final m in msgs)
                  ListTile(
                    leading: Icon(m['emisor'] == 'rayito' ? Icons.wb_sunny_outlined : Icons.person_outline),
                    title: Text(m['texto'] as String),
                    subtitle: Text(
                      '${fechaCorta(fechaLocal(m['fecha'] as String))}'
                      '${m['nivel_riesgo'] != null && m['nivel_riesgo'] != 'sin_riesgo' ? ' · riesgo ${m['nivel_riesgo']}' : ''}',
                    ),
                  ),
              ],
            ),
    );
  }
}
