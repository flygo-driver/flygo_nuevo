import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/comun/soporte_screen.dart';

/// Acceso rápido a soporte desde el inicio del cliente.
class SoporteBotonFlotante extends StatelessWidget {
  const SoporteBotonFlotante({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 16,
      bottom: 16,
      child: FloatingActionButton.small(
        heroTag: 'soporte_cliente_home_fab',
        tooltip: 'Soporte y ayuda',
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SoporteScreen()),
          );
        },
        child: const Icon(Icons.support_agent),
      ),
    );
  }
}