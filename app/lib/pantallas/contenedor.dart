import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../estado/sesion.dart';
import '../widgets/boton_emergencia.dart';
import 'chat.dart';
import 'inicio.dart';
import 'juegos.dart';
import 'perfil.dart';
import 'proximamente.dart';

/// Pantalla principal con la barra inferior de 5 pestañas y el botón de emergencia siempre visible.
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
          InicioPantalla(irAlChat: () => setState(() => _i = 1)),
          const ChatPantalla(),
          const ProximamentePantalla(titulo: 'Agenda', descripcion: 'Aquí podrás agendar con un psicólogo.'),
          const JuegosPantalla(),
          const PerfilPantalla(),
        ];
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _i,
          // las pestañas que no se ven no animan (ahorra batería)
          children: [for (var j = 0; j < paginas.length; j++) TickerMode(enabled: j == _i, child: paginas[j])],
        ),
      ),
      // En el chat el botón de emergencia va en el encabezado para no tapar el campo de texto
      floatingActionButton: _i == 1 ? null : const BotonEmergencia(),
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

