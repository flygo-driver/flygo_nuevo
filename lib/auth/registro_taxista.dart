import 'package:flutter/material.dart';

import 'package:flygo_nuevo/auth/registro_legacy_redirect.dart';

/// Legacy: el registro pasa por [SeleccionUsuario] (SMS / Google / correo).
class RegistroTaxista extends StatelessWidget {
  const RegistroTaxista({super.key});

  @override
  Widget build(BuildContext context) {
    return const RegistroLegacyRedirect(initialRol: 'taxista');
  }
}