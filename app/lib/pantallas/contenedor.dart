import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../widgets/boton_emergencia.dart';
import '../widgets/rayito.dart';
import 'proximamente.dart';

/// Pantalla principal con la barra inferior de 5 pestañas y el botón de emergencia siempre visible.
/// Inicio, Chat y Perfil se completan en la rama 2 de la app.
class ContenedorPantalla extends StatefulWidget {
  const ContenedorPantalla({super.key, this.paginas});

  /// Permite inyectar las páginas reales (rama 2) o de prueba.
  final List<Widget>? paginas;

  @override
  State<ContenedorPantalla> createState() => _ContenedorPantallaState();
}

class _ContenedorPantallaState extends State<ContenedorPantalla> {
  int _i = 0;

  @override
  void initState() {
    super.initState();
    // guarda en el celular la línea de crisis y los contactos por si luego no hay internet
    context.read<Sesion>().guardarDatosEmergencia();
  }

  @override
  Widget build(BuildContext context) {
    final paginas = widget.paginas ??
        [
          const _InicioBasico(),
          const ProximamentePantalla(titulo: 'Chat', descripcion: 'Aquí platicarás con Rayito.'),
          const ProximamentePantalla(titulo: 'Agenda', descripcion: 'Aquí podrás agendar con un psicólogo.'),
          const ProximamentePantalla(titulo: 'Juegos', descripcion: 'Minijuegos para relajarte.'),
          const _PerfilBasico(),
        ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: _i, children: paginas)),
      floatingActionButton: const BotonEmergencia(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (i) => setState(() => _i = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Inicio'),
          NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Chat'),
          NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Agenda'),
          NavigationDestination(
              icon: Icon(Icons.videogame_asset_outlined), selectedIcon: Icon(Icons.videogame_asset), label: 'Juegos'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Perfil'),
        ],
      ),
    );
  }
}

class _InicioBasico extends StatelessWidget {
  const _InicioBasico();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Sesion>();
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Rayito(tamano: 140),
        const SizedBox(height: 16),
        Text('¡Hola, ${s.nombreCorto}!', style: Theme.of(context).textTheme.headlineSmall),
      ]),
    );
  }
}

class _PerfilBasico extends StatelessWidget {
  const _PerfilBasico();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Sesion>();
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(s.usuario?['nombre'] as String? ?? '', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: s.cerrarSesion, child: const Text('Cerrar sesión')),
      ]),
    );
  }
}
