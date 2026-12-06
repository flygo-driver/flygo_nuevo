import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flygo_nuevo/utils/fiscal_error_mensaje_usuario.dart';
import 'package:flygo_nuevo/utils/fiscal_viaje_doc.dart';
import 'package:flygo_nuevo/widgets/factura_fiscal_cta_style.dart';

/// Bloque e-NCF / PDF timbrado DGII en la factura del cliente.
class FacturaFiscalDgiiSection extends StatelessWidget {
  const FacturaFiscalDgiiSection({
    super.key,
    required this.data,
  });

  final Map<String, dynamic> data;

  Future<void> _abrirPdf(BuildContext context, String url) async {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null) return;
    final bool ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No fue posible abrir el documento. Verifique su conexión e intente de nuevo.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme tt = Theme.of(context).textTheme;
    final ButtonStyle ctaFiscalStyle = facturaFiscalVerdeCtaStyle(context);

    final String encf = FiscalViajeDoc.encf(data);
    final String urlPdf = FiscalViajeDoc.urlPdf(data);
    final String securityCode = FiscalViajeDoc.securityCode(data);
    final bool lista = FiscalViajeDoc.facturaFiscalLista(data);
    final bool emitida = FiscalViajeDoc.facturaFiscalEmitida(data);
    final bool generando = FiscalViajeDoc.facturaFiscalEnGeneracion(data);
    final bool errorFiscal = FiscalViajeDoc.errorEmisionFiscal(data);
    final bool pendienteInicial =
        FiscalViajeDoc.facturaFiscalPendienteInicial(data);
    final bool esperandoEleccion =
        FiscalViajeDoc.facturaFiscalEsperandoEleccionCliente(data);

    if (!FiscalViajeDoc.debeMostrarBloqueFiscalCliente(data)) {
      return const SizedBox.shrink();
    }

    return Card(
      elevation: 0,
      color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.verified_outlined, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  'Comprobante fiscal electrónico (DGII)',
                  style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${FiscalViajeDoc.tipoComprobanteFiscalEtiqueta(data)} · '
              'importes en pesos dominicanos (RD\$).',
              style: tt.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (errorFiscal) ...<Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.error_outline_rounded, color: cs.error, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      FiscalErrorMensajeUsuario.desdeTecnico(
                        (data['fiscalV2ErrorMensaje'] ?? '').toString(),
                      ),
                      style: tt.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (esperandoEleccion) ...<Widget>[
              Text(
                'En el apartado superior, seleccione comprobante de consumo (E32) '
                'o factura de crédito fiscal (E31) y pulse '
                '«Solicitar comprobante fiscal» para iniciar el timbre ante la DGII.',
                style: tt.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ] else if (pendienteInicial) ...<Widget>[
              Text(
                'OPEN ASK SERVICE, S.R.L. (RAI DRIVER) está generando su '
                'Comprobante Fiscal Electrónico (e-CF) por los cargos de '
                'intermediación tecnológica — comisión de plataforma e ITBIS —, '
                'en conformidad con la DGII. Este documento no ampara el importe '
                'total del transporte, prestado de forma independiente por el '
                'conductor. La actualización suele completarse en segundos.',
                style: tt.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ] else if (emitida && !lista) ...<Widget>[
              if (encf.isNotEmpty)
                Text(
                  'e-NCF: $encf',
                  style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              if (securityCode.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  'Código de seguridad: $securityCode',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                'Comprobante timbrado correctamente. El archivo PDF puede '
                'publicarse unos instantes después; actualice esta pantalla '
                'si no visualiza el enlace de descarga.',
                style: tt.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
              if (urlPdf.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _abrirPdf(context, urlPdf),
                  style: ctaFiscalStyle,
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Descargar comprobante timbrado (PDF)'),
                ),
              ],
            ] else if (lista) ...<Widget>[
              if (encf.isNotEmpty)
                Text(
                  'e-NCF: $encf',
                  style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              if (securityCode.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  'Código de seguridad: $securityCode',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: urlPdf.isEmpty
                    ? null
                    : () => _abrirPdf(context, urlPdf),
                style: ctaFiscalStyle,
                icon: const Icon(Icons.download_rounded),
                label: const Text('Descargar comprobante timbrado (PDF)'),
              ),
            ] else ...<Widget>[
              Row(
                children: <Widget>[
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: cs.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Emisión en proceso ante la DGII. '
                      'Si el PDF no aparece de inmediato, actualice esta '
                      'pantalla en unos momentos.',
                      style: tt.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
