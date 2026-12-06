import 'package:flutter/material.dart';
import 'package:flygo_nuevo/giras_agencia/fiscal_gira_reserva_doc.dart';
import 'package:flygo_nuevo/widgets/factura_fiscal_dgii_section.dart';

/// Bloque e-CF / PDF DGII en ticket de gira (lee campos fiscales de la reserva).
class GiraReservaFiscalSection extends StatelessWidget {
  const GiraReservaFiscalSection({
    super.key,
    required this.reserva,
  });

  final Map<String, dynamic> reserva;

  @override
  Widget build(BuildContext context) {
    if (!FiscalGiraReservaDoc.debeMostrarBloqueFiscalGiraReserva(reserva)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: FacturaFiscalDgiiSection(
        data: FiscalGiraReservaDoc.uiMapParaBloqueDgii(reserva),
      ),
    );
  }
}