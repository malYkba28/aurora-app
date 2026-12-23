import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../tema.dart';
import '../widgets/boton_emergencia.dart';
import '../widgets/comunes.dart';

const tiposAvatar = {
  'persona': (Icons.face_rounded, 'Persona'),
  'emoji': (Icons.emoji_emotions_rounded, 'Emoji'),
  'animal': (Icons.pets_rounded, 'Animal'),
  'objeto': (Icons.star_rounded, 'Objeto'),
};

const coloresAvatar = [
  ColoresAurora.durazno,
  ColoresAurora.lavanda,
  ColoresAurora.sol,
  Color(0xFF8FD3C1),
  Color(0xFF9CC5F2),
  Color(0xFFF2A0B8),
];

String colorHex(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

Color colorDeHex(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) return ColoresAurora.durazno;
  return Color(int.parse('FF${hex.substring(1)}', radix: 16));
}

/// Dónde va cada accesorio y cómo se dibuja (versión 2D; el 3D llega en la etapa 3 con los modelos).
const accesorios = <String, (IconData, String)>{
  'gorro_lana': (Icons.ac_unit, 'cabeza'),
  'corona_flores': (Icons.local_florist, 'cabeza'),
  'sombrero_sol': (Icons.wb_sunny, 'cabeza'),
  'audifonos': (Icons.headphones, 'cabeza'),
  'halo_rayito': (Icons.brightness_7, 'cabeza'),
  'lentes_redondos': (Icons.visibility, 'cara'),
  'lentes_estrella': (Icons.auto_awesome, 'cara'),
  'bufanda': (Icons.waves, 'cuello'),
  'mono': (Icons.cruelty_free, 'cuello'),
  // De temporada (eventos)
  'gorro_festivo': (Icons.celebration, 'cabeza'),
  'corazon': (Icons.favorite, 'cuello'),
  'corona_mariposas': (Icons.spa, 'cabeza'),
  'liston_salud_mental': (Icons.volunteer_activism, 'cuello'),
  'flor_cempasuchil': (Icons.filter_vintage, 'cabeza'),
};

/// Vista del avatar en 2D, con sus accesorios puestos.
class VistaAvatar extends StatelessWidget {
  const VistaAvatar({super.key, required this.tipo, required this.color, this.tamano = 96, this.puestos = const []});
  final String tipo;
  final Color color;
  final double tamano;
  final List<String> puestos;

  @override
  Widget build(BuildContext context) {
    Widget? en(String slot) {
      final c = puestos.where((p) => accesorios[p]?.$2 == slot).firstOrNull;
      if (c == null) return null;
      // en una insignia de color para que se distinga sobre la cara del avatar
      return Container(
        padding: EdgeInsets.all(tamano * 0.03),
        decoration: BoxDecoration(
          color: ColoresAurora.sol,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Icon(accesorios[c]!.$1, size: tamano * 0.22, color: ColoresAurora.noche, semanticLabel: c),
      );
    }

    final cabeza = en('cabeza'), cara = en('cara'), cuello = en('cuello');
    return SizedBox(
      width: tamano,
      height: tamano * 1.15,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        Positioned(
          top: tamano * 0.15,
          child: CircleAvatar(
            radius: tamano / 2,
            backgroundColor: color,
            child: Icon(tiposAvatar[tipo]?.$1 ?? Icons.face_rounded, size: tamano * 0.55, color: ColoresAurora.noche),
          ),
        ),
        if (cabeza != null) Positioned(top: 0, child: cabeza),
        if (cara != null) Positioned(top: tamano * 0.15, right: 0, child: cara),
        if (cuello != null) Positioned(bottom: -tamano * 0.05, child: cuello),
      ]),
    );
  }
}

/// Paso 6 del registro (y editar desde Perfil): crear el avatar (RF07).
class AvatarPantalla extends StatefulWidget {
  const AvatarPantalla({super.key, this.editando = false});
  final bool editando;

  @override
  State<AvatarPantalla> createState() => _AvatarPantallaState();
}

class _AvatarPantallaState extends State<AvatarPantalla> {
  String _tipo = 'animal';
  Color _color = ColoresAurora.durazno;
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    if (widget.editando) _cargar();
  }

  Future<void> _cargar() async {
    try {
      final a = await context.read<Sesion>().api.get('/avatar') as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _tipo = a['tipo_base'] as String;
        _color = colorDeHex((a['configuracion'] as Map?)?['color'] as String?);
      });
    } catch (_) {
      // sin avatar todavía
    }
  }

  Future<void> _guardar() async {
    setState(() => _cargando = true);
    final s = context.read<Sesion>();
    try {
      await s.api.put('/avatar', {'tipo_base': _tipo, 'configuracion': {'color': colorHex(_color)}});
      if (widget.editando) {
        if (mounted) Navigator.of(context).pop(true);
      } else {
        await s.refrescar();
      }
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.editando ? 'Mi avatar' : 'Crea tu avatar')),
      floatingActionButton: const BotonEmergencia(),
      body: SafeArea(
        child: Centrado(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(child: VistaAvatar(tipo: _tipo, color: _color, tamano: 140)),
              const SizedBox(height: 24),
              Text('¿Cómo quieres que se vea?', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in tiposAvatar.entries)
                    ChoiceChip(
                      key: Key('avatar_${e.key}'),
                      label: Text(e.value.$2),
                      avatar: Icon(e.value.$1),
                      selected: _tipo == e.key,
                      onSelected: (_) => setState(() => _tipo = e.key),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Color', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final c in coloresAvatar)
                    Semantics(
                      label: 'Color ${colorHex(c)}',
                      selected: _color == c,
                      button: true,
                      child: GestureDetector(
                        onTap: () => setState(() => _color = c),
                        child: CircleAvatar(
                          radius: 22,
                          backgroundColor: _color == c ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
                          child: CircleAvatar(radius: 18, backgroundColor: c),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 32),
              FilledButton(
                key: const Key('avatar_guardar'),
                onPressed: _cargando ? null : _guardar,
                child: Text(widget.editando ? 'Guardar' : 'Listo'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
