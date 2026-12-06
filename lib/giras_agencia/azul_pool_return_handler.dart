import 'package:flutter/material.dart';

import 'package:flygo_nuevo/giras_agencia/azul_pool_reserva_service.dart';
import 'package:flygo_nuevo/pantallas/servicios_extras/pool_gira_ticket_page.dart';

/// Retorno AZUL → reserva pool/gira (deep link con poolId + reservaId).
class AzulPoolReturnHandler {
  AzulPoolReturnHandler._();

  static bool deepLinkEsPoolGira(Uri uri) {
    final poolId = (uri.queryParameters['poolId'] ?? '').trim();
    final reservaId = (uri.queryParameters['reservaId'] ?? '').trim();
    return poolId.isNotEmpty && reservaId.isNotEmpty;
  }

  static Future<void> reconciliarAlReanudar() async {
    final poolId = AzulPoolReservaService.poolPagoEnCursoId;
    final reservaId = AzulPoolReservaService.reservaPagoEnCursoId;
    if (poolId == null ||
        poolId.isEmpty ||
        reservaId == null ||
        reservaId.isEmpty) {
      return;
    }
    await reconciliar(poolId: poolId, reservaId: reservaId);
  }

  static Future<void> reconciliar({
    required String poolId,
    required String reservaId,
    BuildContext? context,
    String estadoDeepLink = '',
  }) async {
    try {
      final res = await AzulPoolReservaService.verifyPayment(
        poolId: poolId,
        reservaId: reservaId,
      );
      final captured = res['captured'] == true ||
          res['estado']?.toString().toLowerCase() == 'pagado';
      if (captured) {
        AzulPoolReservaService.limpiarPagoEnCurso();
        if (context != null && context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('Pago con tarjeta confirmado. Tu asiento está pagado.'),
              backgroundColor: Colors.green,
            ),
          );
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => PoolGiraTicketPage(
                poolId: poolId,
                reservaId: reservaId,
              ),
            ),
          );
        }
        return;
      }
      if (estadoDeepLink == 'declinado' || estadoDeepLink == 'cancelado') {
        if (context != null && context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('El pago con tarjeta no se completó. Podés intentar de nuevo.'),
            ),
          );
        }
      }
    } catch (_) {
      // Webhook/return puede aplicar captura después; el usuario revisa Mis giras.
    }
  }
}