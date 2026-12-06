import 'package:flutter/material.dart';

import 'package:flygo_nuevo/giras_agencia/agencia_wallet_service.dart';
import 'package:flygo_nuevo/giras_agencia/giras_agencia_config_service.dart';
import 'package:flygo_nuevo/servicios/finance_config_service.dart';

/// Muestra saldo prepago y deuda de agencia cuando `girasAgenciaPagosV2` está activo.
class OrganizadorAgenciaWalletCard extends StatelessWidget {
  const OrganizadorAgenciaWalletCard({super.key});

  @override
  Widget build(BuildContext context) {
    if (!FinanceConfigService.girasAgenciaPagosV2) {
      return const SizedBox.shrink();
    }
  return StreamBuilder(
      stream: AgenciaWalletService.streamAgenciaActual(),
      builder: (context, snap) {
        final data = snap.data?.data();
        final saldo = AgenciaWalletService.saldoPrepago(data);
        final deuda = AgenciaWalletService.deudaComision(data);
        final bloqueada = AgenciaWalletService.publicacionBloqueada(data);
        final pct = GirasAgenciaConfigService.comisionPct;

        return Card(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Prepago agencia (comisión por cupo)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text('Saldo prepago: RD\$${saldo.toStringAsFixed(2)}'),
                Text('Deuda comisión: RD\$${deuda.toStringAsFixed(2)}'),
                Text('Comisión RAI: ${pct.toStringAsFixed(0)}% por asiento vendido'),
                if (bloqueada) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Publicación bloqueada: recargá o pagá la deuda. Contactá soporte RAI.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}