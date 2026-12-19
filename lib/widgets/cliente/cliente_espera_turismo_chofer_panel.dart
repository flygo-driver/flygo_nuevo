import 'package:flutter/material.dart';

import 'package:flygo_nuevo/design_system/rai_ds_colors.dart';
import 'package:flygo_nuevo/servicios/asignacion_turismo_repo.dart';
import 'package:flygo_nuevo/widgets/cliente_viaje_espera_cronometro.dart';
import 'package:flygo_nuevo/widgets/turismo_mensaje_operaciones_panel.dart';

/// Espera de chofer turístico dentro de [ViajeEnCursoCliente] (misma UX que pool).
class ClienteEsperaTurismoChoferPanel extends StatelessWidget {
  const ClienteEsperaTurismoChoferPanel({
    super.key,
    required this.viajeId,
    required this.viajeData,
    required this.inicioEspera,
  });

  final String viajeId;
  final Map<String, dynamic> viajeData;
  final DateTime inicioEspera;

  @override
  Widget build(BuildContext context) {
    final String titulo =
        AsignacionTurismoRepo.tituloEsperaTurismoCliente(viajeData);
    final String subtitulo =
        AsignacionTurismoRepo.subtituloEsperaTurismoCliente(viajeData);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          titulo,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: RaiDsColors.gold,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitulo,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 14),
        ClienteViajeEsperaCronometro(
          inicio: inicioEspera,
          modo: ClienteViajeEsperaCronometroModo.busquedaConductor,
          compacto: true,
        ),
        const SizedBox(height: 16),
        TurismoMensajeOperacionesPanel(
          viajeId: viajeId,
          origenPantalla: 'viaje_en_curso',
        ),
      ],
    );
  }
}