import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/utils/fiscal_viaje_doc.dart';
import 'package:flygo_nuevo/widgets/factura_fiscal_en_comprobante.dart';

/// Bloque fiscal DGII (Pronosoft / e-NCF) enlazado a `viajes/{id}`.
///
/// Reutilizable en comprobante Bola (viaje espejo) y cualquier pantalla fuera de
/// [FacturaViaje] sin duplicar lógica de emisión (backend congelado).
class ViajeFiscalClienteStreamBlock extends StatelessWidget {
  const ViajeFiscalClienteStreamBlock({
    super.key,
    required this.viajeId,
    required this.role,
    this.sinViajeEnlazadoChild,
    this.viajeInexistenteChild,
    this.viajeNoCompletadoChild,
    this.taxistaReferenciaChild,
    this.omitirEleccionSiEmitida = true,
  });

  final String viajeId;
  final String role;

  /// Cuando [viajeId] está vacío (p. ej. Bola sin espejo).
  final Widget? sinViajeEnlazadoChild;

  final Widget? viajeInexistenteChild;
  final Widget? viajeNoCompletadoChild;
  final Widget Function(BuildContext context, Map<String, dynamic> viajeData)?
      taxistaReferenciaChild;

  /// Si ya hay e-NCF, no repetir panel E32/E31 (el usuario pudo ver [FacturaViaje]).
  final bool omitirEleccionSiEmitida;

  @override
  Widget build(BuildContext context) {
    final String vid = viajeId.trim();
    if (vid.isEmpty) {
      return sinViajeEnlazadoChild ?? const SizedBox.shrink();
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('viajes').doc(vid).snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const SizedBox(
            height: 48,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        if (!snap.hasData || !snap.data!.exists) {
          return viajeInexistenteChild ?? const SizedBox.shrink();
        }
        final Map<String, dynamic> viajeData =
            snap.data!.data() ?? <String, dynamic>{};
        if (!FiscalViajeDoc.viajeCompletadoParaFiscalUi(viajeData)) {
          return viajeNoCompletadoChild ?? const SizedBox.shrink();
        }

        final bool esCliente = role.trim().toLowerCase() == 'cliente';
        if (!esCliente) {
          if (taxistaReferenciaChild != null) {
            return taxistaReferenciaChild!(context, viajeData);
          }
          if (FiscalViajeDoc.facturaFiscalEmitida(viajeData)) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'e-NCF DGII: ${FiscalViajeDoc.encf(viajeData)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            );
          }
          return const SizedBox.shrink();
        }

        return FacturaFiscalEnComprobante(
          viajeId: vid,
          data: viajeData,
          role: role,
          omitirEleccionSiEmitida: omitirEleccionSiEmitida,
        );
      },
    );
  }
}