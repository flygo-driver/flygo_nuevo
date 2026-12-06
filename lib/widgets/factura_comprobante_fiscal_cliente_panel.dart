import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/servicios/cliente_fiscal_viaje_service.dart';
import 'package:flygo_nuevo/utils/fiscal_error_mensaje_usuario.dart';
import 'package:flygo_nuevo/utils/fiscal_viaje_doc.dart';
import 'package:flygo_nuevo/widgets/cliente/cliente_rnc_credito_fiscal_field.dart';
import 'package:flygo_nuevo/widgets/factura_fiscal_cta_style.dart';

enum _TipoComprobanteFiscal { consumo, credito }

/// En la factura: elegir consumo (E32) o crédito fiscal (E31) y disparar emisión DGII.
class FacturaComprobanteFiscalClientePanel extends StatefulWidget {
  const FacturaComprobanteFiscalClientePanel({
    super.key,
    required this.viajeId,
    required this.data,
  });

  final String viajeId;
  final Map<String, dynamic> data;

  @override
  State<FacturaComprobanteFiscalClientePanel> createState() =>
      _FacturaComprobanteFiscalClientePanelState();
}

class _FacturaComprobanteFiscalClientePanelState
    extends State<FacturaComprobanteFiscalClientePanel> {
  late final TextEditingController _rncCtrl;
  _TipoComprobanteFiscal _tipo = _TipoComprobanteFiscal.consumo;
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    final String rnc =
        (widget.data['rncFiscal'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    _rncCtrl = TextEditingController(text: rnc);
    if (rnc.length >= 9) {
      _tipo = _TipoComprobanteFiscal.credito;
    }
  }

  @override
  void didUpdateWidget(covariant FacturaComprobanteFiscalClientePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (FiscalViajeDoc.encf(oldWidget.data).isEmpty &&
        FiscalViajeDoc.encf(widget.data).isNotEmpty) {
      setState(() => _enviando = false);
    }
  }

  @override
  void dispose() {
    _rncCtrl.dispose();
    super.dispose();
  }

  bool get _yaEmitido => FiscalViajeDoc.facturaFiscalEmitida(widget.data);

  /// Solo mientras el backend timbra automático (no cuando espera tu elección).
  bool get _generando => FiscalViajeDoc.facturaFiscalEnGeneracion(widget.data);

  bool get _esperandoEleccion =>
      FiscalViajeDoc.facturaFiscalEsperandoEleccionCliente(widget.data);

  void _mostrarSnack(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje)),
    );
  }

  void _onTapSolicitar() {
    if (_yaEmitido) {
      _mostrarSnack('Este viaje ya tiene comprobante fiscal emitido.');
      return;
    }
    if (_generando && !_esperandoEleccion) {
      _mostrarSnack(
        'Emisión automática en curso. Actualice esta pantalla en unos segundos '
        'o espere a que aparezca el e-NCF.',
      );
      return;
    }
    if (_enviando) return;
    unawaited(_solicitar());
  }

  Future<void> _solicitar() async {
    if (_enviando || _yaEmitido) return;

    String? rnc;
    if (_tipo == _TipoComprobanteFiscal.credito) {
      final String? err =
          ClienteRncCreditoFiscalField.mensajeErrorValidacion(_rncCtrl.text);
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
        return;
      }
      rnc = ClienteRncCreditoFiscalField.normalizadoOpcional(_rncCtrl.text);
      if (rnc == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ingresá un RNC válido para factura de crédito fiscal.'),
          ),
        );
        return;
      }
    }

    setState(() => _enviando = true);
    try {
      final Map<String, dynamic> res =
          await ClienteFiscalViajeService.solicitarEmision(
        viajeId: widget.viajeId,
        tipo: _tipo == _TipoComprobanteFiscal.credito ? 'credito' : 'consumo',
        rnc: rnc,
      );
      if (!mounted) return;
      if (res['yaEmitido'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Este viaje ya cuenta con comprobante fiscal emitido.'),
          ),
        );
        return;
      }
      if (res['emitido'] == true || res['ok'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Solicitud registrada. El e-CF se mostrará en esta pantalla '
              'en cuanto DGII confirme el timbre.',
            ),
          ),
        );
      } else if (res['fiscalV2Error'] == true) {
        final String tecnico =
            (res['fiscalV2ErrorMensaje'] ?? 'Error al emitir').toString();
        _mostrarSnack(FiscalErrorMensajeUsuario.resumenSnack(tecnico));
      } else {
        _mostrarSnack(
          'No se pudo completar la emisión en este intento. '
          'Verifique su conexión y pulse de nuevo; si persiste, contacte soporte RAI.',
        );
      }
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      final String msg = FiscalErrorMensajeUsuario.resumenSnack(
        e.message ?? 'No fue posible procesar la solicitud.',
      );
      _mostrarSnack(msg);
    } catch (e) {
      if (!mounted) return;
      _mostrarSnack(
        FiscalErrorMensajeUsuario.resumenSnack(e.toString()),
      );
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FiscalViajeDoc.viajeCompletadoParaFiscalUi(widget.data)) {
      return const SizedBox.shrink();
    }

    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme tt = Theme.of(context).textTheme;
    final ButtonStyle ctaFiscalStyle = facturaFiscalVerdeCtaStyle(context);
    final String etiquetaActual =
        FiscalViajeDoc.tipoComprobanteFiscalEtiqueta(widget.data);

    return Card(
      elevation: 0,
      color: cs.primaryContainer.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.receipt_long_rounded, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  'Solicitud de comprobante fiscal (DGII)',
                  style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _yaEmitido
                  ? 'Estado: emitido — $etiquetaActual'
                  : 'Seleccione el tipo de e-CF. Emisor: OPEN ASK SERVICE, S.R.L. '
                      '(RNC 1-32-01176-7), por servicios de intermediación tecnológica. '
                      'El transporte es prestado de manera independiente por el conductor.',
              style: tt.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (!_yaEmitido) ...<Widget>[
              const SizedBox(height: 14),
              SegmentedButton<_TipoComprobanteFiscal>(
                segments: const <ButtonSegment<_TipoComprobanteFiscal>>[
                  ButtonSegment<_TipoComprobanteFiscal>(
                    value: _TipoComprobanteFiscal.consumo,
                    label: Text('Consumo'),
                    icon: Icon(Icons.person_outline, size: 18),
                  ),
                  ButtonSegment<_TipoComprobanteFiscal>(
                    value: _TipoComprobanteFiscal.credito,
                    label: Text('Crédito fiscal'),
                    icon: Icon(Icons.business_outlined, size: 18),
                  ),
                ],
                selected: <_TipoComprobanteFiscal>{_tipo},
                onSelectionChanged: (Set<_TipoComprobanteFiscal> s) {
                  setState(() => _tipo = s.first);
                },
              ),
              const SizedBox(height: 6),
              Text(
                _tipo == _TipoComprobanteFiscal.consumo
                    ? 'Comprobante de consumo electrónico (E32). No requiere RNC.'
                    : 'Factura de crédito fiscal electrónica (E31). '
                        'Requiere RNC válido del contribuyente.',
                style: tt.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.3,
                ),
              ),
              if (_tipo == _TipoComprobanteFiscal.credito) ...<Widget>[
                const SizedBox(height: 12),
                ClienteRncCreditoFiscalField(
                  controller: _rncCtrl,
                  fondoOscuro: Theme.of(context).brightness == Brightness.dark,
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _yaEmitido ? null : _onTapSolicitar,
                style: ctaFiscalStyle,
                icon: _enviando || (_generando && !_esperandoEleccion)
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: kFacturaFiscalCtaForeground,
                        ),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(
                  _enviando || (_generando && !_esperandoEleccion)
                      ? 'Emisión en curso…'
                      : 'Solicitar comprobante fiscal',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}