import 'package:flutter/material.dart';

import 'package:flygo_nuevo/auth/seleccion_usuario.dart';

/// Rutas legacy `/registro_*` → bienvenida unificada.
class RegistroLegacyRedirect extends StatelessWidget {
  const RegistroLegacyRedirect({
    super.key,
    required this.initialRol,
  });

  final String initialRol;

  @override
  Widget build(BuildContext context) {
    return SeleccionUsuario(
      initialRol: initialRol.trim().toLowerCase() == 'taxista'
          ? 'taxista'
          : 'cliente',
      showBackButton: true,
    );
  }
}