import 'package:flutter/material.dart';

import 'package:flygo_nuevo/utils/fiscal_viaje_doc.dart';
import 'package:flygo_nuevo/widgets/factura_comprobante_fiscal_cliente_panel.dart';
import 'package:flygo_nuevo/widgets/factura_fiscal_dgii_section.dart';

/// Bloque fiscal único en comprobantes ligados a `viajes/{id}` (Pronosoft / DGII).
///
/// Cliente: elección E32/E31 + e-NCF/PDF. Conductor: mismo timbre en lectura
/// (el pasajero dispara emisión desde su app cuando aplica).
class FacturaFiscalEnComprobante extends StatelessWidget {
  const FacturaFiscalEnComprobante({
    super.key,
    required this.viajeId,
    required this.data,
    required this.role,
    this.omitirEleccionSiEmitida = false,
  });

  final String viajeId;
  final Map<String, dynamic> data;
  final String role;
  final bool omitirEleccionSiEmitida;

  @override
  Widget build(BuildContext context) {
    if (!FiscalViajeDoc.debeMostrarBloqueFiscalCliente(data)) {
      return const SizedBox.shrink();
    }

    final bool esCliente = role.trim().toLowerCase() == 'cliente';

    if (esCliente) {
      final bool emitida = FiscalViajeDoc.facturaFiscalEmitida(data);
      final bool esperando =
          FiscalViajeDoc.facturaFiscalEsperandoEleccionCliente(data);
      final bool mostrarPanel =
          !omitirEleccionSiEmitida || !emitida || esperando;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mostrarPanel) ...[
            FacturaComprobanteFiscalClientePanel(
              viajeId: viajeId,
              data: data,
            ),
            const SizedBox(height: 10),
          ],
          FacturaFiscalDgiiSection(data: data),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (FiscalViajeDoc.facturaFiscalEsperandoEleccionCliente(data))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'El pasajero debe elegir comprobante de consumo (E32) o crédito '
              'fiscal (E31) en su factura del viaje para completar el timbre DGII.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    height: 1.35,
                  ),
            ),
          ),
        FacturaFiscalDgiiSection(data: data),
      ],
    );
  }
}