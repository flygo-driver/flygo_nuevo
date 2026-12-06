import 'package:flutter/material.dart';

import 'package:flygo_nuevo/widgets/configuracion_bancaria.dart';

/// Wrapper para retiros billetera v2: reutiliza el formulario existente.
class DatosBancariosScreen extends StatelessWidget {
  const DatosBancariosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ConfiguracionBancaria();
  }
}
