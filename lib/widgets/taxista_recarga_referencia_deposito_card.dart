import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flygo_nuevo/utils/recarga_prepago_referencia.dart';

/// Referencia obligatoria en concepto de transferencia (prepago conductor).
class TaxistaRecargaReferenciaDepositoCard extends StatelessWidget {
  const TaxistaRecargaReferenciaDepositoCard({
    super.key,
    required this.referencia,
    this.compacto = false,
  });

  final String referencia;
  final bool compacto;

  Future<void> _copiar(BuildContext context) async {
    final ref = RecargaPrepagoReferencia.normalizar(referencia);
    if (ref.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: ref));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Referencia copiada. Pegala en el concepto de la transferencia.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ref = RecargaPrepagoReferencia.normalizar(referencia);
    if (ref.isEmpty) return const SizedBox.shrink();

    final TextStyle refStyle = TextStyle(
      color: cs.primary,
      fontSize: compacto ? 18 : 20,
      fontWeight: FontWeight.w900,
      letterSpacing: 0.6,
      height: 1.2,
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compacto ? 12 : 14),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.primary.withValues(alpha: 0.65), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.tag_rounded, color: cs.primary, size: compacto ? 22 : 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Referencia de depósito',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w800,
                    fontSize: compacto ? 14 : 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            ref,
            style: refStyle,
          ),
          const SizedBox(height: 8),
          Text(
            'Incluí esta referencia en el concepto o detalle de tu transferencia '
            'al banco. Así administración RAI identifica tu depósito al instante.',
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: compacto ? 11.5 : 12,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              onPressed: () => _copiar(context),
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copiar referencia'),
            ),
          ),
        ],
      ),
    );
  }
}