import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flygo_nuevo/modelo/recarga_comision_taxista.dart';
import 'package:flygo_nuevo/servicios/azul_acceso_service.dart';
import 'package:flygo_nuevo/servicios/pagos/azul_payment_service.dart';
import 'package:flygo_nuevo/navegacion/taxista_recarga_azul_nav.dart';
import 'package:flygo_nuevo/servicios/pagos_taxista_repo.dart';
import 'package:flygo_nuevo/servicios/rai_modo_sesion_service.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
import 'package:flygo_nuevo/widgets/azul_card_brands_row.dart';

/// Recarga prepago taxista con tarjeta débito (AZUL). Flag OFF → no se muestra.
class RaiRecargaTarjetaPanel extends StatefulWidget {
  const RaiRecargaTarjetaPanel({
    super.key,
    required this.montoSugeridoRd,
    this.uidTaxista,
    this.fondoOscuro = false,
  });

  final double montoSugeridoRd;
  final String? uidTaxista;
  final bool fondoOscuro;

  @override
  State<RaiRecargaTarjetaPanel> createState() => _RaiRecargaTarjetaPanelState();
}

class _RaiRecargaTarjetaPanelState extends State<RaiRecargaTarjetaPanel>
    with WidgetsBindingObserver {
  static const List<double> _montos = <double>[200, 500, 700];

  final TextEditingController _montoCtrl = TextEditingController();

  bool _cargando = false;
  bool _verificando = false;
  bool _cancelando = false;
  double? _montoElegido;
  String? _recargaIdPendiente;

  String get _uid =>
      (widget.uidTaxista ?? FirebaseAuth.instance.currentUser?.uid ?? '').trim();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final double sugerido = widget.montoSugeridoRd;
    _montoElegido = _montos.contains(sugerido) ? sugerido : 200;
    _montoCtrl.text = (_montoElegido ?? 200).toStringAsFixed(0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _montoCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _recargaIdPendiente != null &&
        !_verificando) {
      _verificarRecargaAlVolver();
    }
  }

  double? _montoDesdeCampo() {
    final raw = _montoCtrl.text.trim().replaceAll(',', '.');
    if (raw.isEmpty) return _montoElegido;
    return double.tryParse(raw);
  }

  Future<void> _verificarRecargaAlVolver() async {
    final recargaId = _recargaIdPendiente;
    if (recargaId == null || recargaId.isEmpty || _verificando) return;
    if (!AzulAccesoService.recargaPrepagoHabilitadaParaSesionActual()) return;

    _verificando = true;
    try {
      final res = await AzulPaymentService.verifyRecargaTaxista(
        recargaId: recargaId,
      );
      if (!mounted) return;
      if (TaxistaRecargaAzulNav.recargaCapturada(res)) {
        setState(() => _recargaIdPendiente = null);
      }
      await TaxistaRecargaAzulNav.retomarTrasRecargaAzul(
        verifyRes: res,
        recargaId: recargaId,
        snackContext: context,
        yaEnMisPagos: true,
      );
    } catch (_) {
      // El stream de recargas/billetera actualizará si AZUL ya capturó.
    } finally {
      _verificando = false;
    }
  }

  Future<void> _continuarRecargaPendiente(RecargaComisionTaxista pendiente) async {
    final monto = pendiente.montoElegidoRd ?? pendiente.montoDeclaradoRd;
    final order = pendiente.azulOrderId?.trim() ?? '';
    if (order.isEmpty) {
      await _cancelarRecargaPendiente(pendiente.id);
      await _recargarConTarjeta(forzarMonto: monto >= 200 ? monto : 200);
      return;
    }
    setState(() => _recargaIdPendiente = pendiente.id);
    AzulPaymentService.registrarRecargaPagoEnCurso(pendiente.id);
    if (_uid.isNotEmpty) {
      await RaiModoSesionService.activarModoConductor(_uid);
    }
    await _abrirUrlAzul(AzulPaymentService.launchUrlDesdeOrderId(order));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Abrimos AZUL para completar tu recarga pendiente.'),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _abrirUrlAzul(String url) async {
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'No se pudo abrir AZUL. Revisá que tengas navegador o la app bancaria.',
        ),
        backgroundColor: Colors.orange,
      ),
    );
  }

  Future<void> _aplicarSesionAzul(AzulPaymentSessionResult res) async {
    final recargaId = res.recargaId?.trim();
    if (recargaId != null && recargaId.isNotEmpty) {
      setState(() => _recargaIdPendiente = recargaId);
      AzulPaymentService.registrarRecargaPagoEnCurso(recargaId);
    }
    if (_uid.isNotEmpty) {
      await RaiModoSesionService.activarModoConductor(_uid);
    }
    final url = res.launchUrl ?? '';
    await _abrirUrlAzul(url);
    if (!mounted) return;
    final String aviso = res.reused
        ? 'Reanudamos tu pago en AZUL. Completalo y volvé a la app.'
        : res.useStub
            ? 'Sesión AZUL recarga abierta (staging). Al aprobar, se desbloquea automático.'
            : 'Completá el pago en AZUL. Al aprobar, tu saldo se acredita y se desbloquea solo.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(aviso),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> _mostrarAvisoRecarga({
    required String titulo,
    required String mensaje,
    String? recargaIdPendiente,
    double? montoPendienteRd,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: Text(titulo),
          content: SingleChildScrollView(child: Text(mensaje)),
          actions: [
            if (recargaIdPendiente != null && recargaIdPendiente.isNotEmpty)
              TextButton(
                onPressed: _cancelando
                    ? null
                    : () async {
                        Navigator.of(ctx).pop();
                        await _cancelarRecargaPendiente(recargaIdPendiente);
                      },
                child: const Text('Cancelar recarga'),
              ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Entendido'),
            ),
            if (montoPendienteRd != null && montoPendienteRd >= 200)
              FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  setState(() {
                    _montoElegido = montoPendienteRd;
                    _montoCtrl.text = montoPendienteRd.toStringAsFixed(0);
                  });
                  unawaited(_recargarConTarjeta(forzarMonto: montoPendienteRd));
                },
                child: Text('Pagar ${FormatosMoneda.rd(montoPendienteRd)}'),
              ),
          ],
        );
      },
    );
  }

  Future<void> _cancelarRecargaPendiente(String recargaId) async {
    if (_cancelando) return;
    setState(() => _cancelando = true);
    try {
      final ok = await AzulPaymentService.cancelarRecargaTaxistaPendiente(
        recargaId: recargaId,
      );
      if (!mounted) return;
      if (ok) {
        if (_recargaIdPendiente == recargaId) {
          setState(() => _recargaIdPendiente = null);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Recarga cancelada. Ya podés iniciar otra con el monto que quieras.',
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo cancelar. Intenta de nuevo o espera unos minutos.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelando = false);
    }
  }

  Future<void> _recargarConTarjeta({double? forzarMonto}) async {
    final monto = forzarMonto ?? _montoDesdeCampo();
    if (monto == null || monto < 200) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El monto mínimo de recarga es RD\$200.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (_cargando) return;
    setState(() => _cargando = true);
    try {
      final res =
          await AzulPaymentService.createRecargaTaxistaSession(montoRd: monto);
      if (!mounted) return;
      if (res.omitido) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recarga con tarjeta aún no activa (flag OFF).'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
      if (res.notConfigured) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.message ?? 'AZUL cableado: falta configurar credenciales.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
      if (res.failedPrecondition) {
        final msg = res.message ?? 'No se pudo iniciar la recarga.';
        final raw = msg;
        double? montoPend;
        if (raw.contains('RD\$')) {
          final match = RegExp(r'RD\$([0-9]+(?:\.[0-9]+)?)').firstMatch(raw);
          montoPend = match != null ? double.tryParse(match.group(1)!) : null;
        }
        await _mostrarAvisoRecarga(
          titulo: 'Recarga en curso',
          mensaje: msg,
          recargaIdPendiente: _recargaIdPendiente,
          montoPendienteRd: montoPend,
        );
        return;
      }
      if (!res.ok) {
        await _mostrarAvisoRecarga(
          titulo: 'Recarga con tarjeta',
          mensaje: res.message ?? 'No se pudo conectar con AZUL.',
        );
        return;
      }
      await _aplicarSesionAzul(res);
    } catch (e) {
      if (!mounted) return;
      await _mostrarAvisoRecarga(
        titulo: 'Recarga con tarjeta',
        mensaje: 'Ocurrió un error al conectar con AZUL. Intenta de nuevo.',
      );
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  RecargaComisionTaxista? _recargaTarjetaPendiente(
    List<RecargaComisionTaxista> list,
  ) {
    for (final RecargaComisionTaxista r in list) {
      if (r.estado == 'pendiente_pago_azul') return r;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (!AzulAccesoService.recargaPrepagoHabilitadaParaSesionActual()) {
      return const SizedBox.shrink();
    }

    final cs = Theme.of(context).colorScheme;
    final labelColor =
        widget.fondoOscuro ? Colors.white54 : cs.onSurfaceVariant;
    final valueColor = widget.fondoOscuro ? Colors.white : cs.onSurface;
    final uid = _uid;

    Widget panelBody({
      RecargaComisionTaxista? pendiente,
    }) {
      final double? montoPend = pendiente == null
          ? null
          : (pendiente.montoElegidoRd ?? pendiente.montoDeclaradoRd);
      if (pendiente != null && _recargaIdPendiente != pendiente.id) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() => _recargaIdPendiente = pendiente.id);
          }
        });
      }

      return Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: widget.fondoOscuro
              ? const Color(0xFF1A1A1A)
              : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.fondoOscuro
                ? Colors.tealAccent.withValues(alpha: 0.35)
                : Colors.teal.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Opción 2 · Tarjeta de débito (AZUL)',
              style: TextStyle(
                color: valueColor,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Alternativa a la transferencia: comprá crédito RAI al instante. '
              'Si estabas bloqueado por saldo bajo, al aprobar el pago se desbloquea solo.',
              style: TextStyle(color: labelColor, fontSize: 12, height: 1.35),
            ),
            if (pendiente != null && montoPend != null && montoPend >= 200) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Tenés un pago de ${FormatosMoneda.rd(montoPend)} pendiente en AZUL.',
                      style: TextStyle(
                        color: valueColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: _cargando
                                ? null
                                : () => unawaited(
                                      _continuarRecargaPendiente(pendiente),
                                    ),
                            child: const Text('Continuar en AZUL'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: _cancelando
                              ? null
                              : () => unawaited(
                                    _cancelarRecargaPendiente(pendiente.id),
                                  ),
                          child: _cancelando
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text('Cancelar'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _montos.map((m) {
                final sel = _montoElegido == m;
                return ChoiceChip(
                  label: Text(FormatosMoneda.rd(m)),
                  selected: sel,
                  onSelected: _cargando
                      ? null
                      : (_) {
                          setState(() {
                            _montoElegido = m;
                            _montoCtrl.text = m.toStringAsFixed(0);
                          });
                        },
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _montoCtrl,
              enabled: !_cargando,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: TextStyle(color: valueColor, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                labelText: 'Monto a pagar con débito (RD\$)',
                labelStyle: TextStyle(color: labelColor, fontSize: 13),
                hintText: 'Mínimo 200',
                filled: true,
                fillColor: widget.fondoOscuro
                    ? Colors.white.withValues(alpha: 0.06)
                    : cs.surface.withValues(alpha: 0.65),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              onChanged: (v) {
                final parsed = double.tryParse(v.trim().replaceAll(',', '.'));
                if (parsed == null) {
                  if (_montoElegido != null) {
                    setState(() => _montoElegido = null);
                  }
                  return;
                }
                double? match;
                for (final double m in _montos) {
                  if ((m - parsed).abs() < 1e-6) {
                    match = m;
                    break;
                  }
                }
                setState(() => _montoElegido = match);
              },
            ),
            const SizedBox(height: 10),
            AzulCardBrandsRow(
              compact: widget.fondoOscuro,
              darkSurface: widget.fondoOscuro,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _cargando ? null : () => unawaited(_recargarConTarjeta()),
              icon: _cargando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.credit_card),
              label: Text(
                _cargando
                    ? 'Conectando…'
                    : 'Pagar ${FormatosMoneda.rd(_montoDesdeCampo() ?? _montoElegido ?? 200)} con débito',
              ),
            ),
          ],
        ),
      );
    }

    if (uid.isEmpty) {
      return panelBody();
    }

    return StreamBuilder<List<RecargaComisionTaxista>>(
      stream: PagosTaxistaRepo.streamRecargasComisionPorTaxista(uid, limite: 20),
      builder: (context, snap) {
        final pendiente = _recargaTarjetaPendiente(snap.data ?? const []);
        return panelBody(pendiente: pendiente);
      },
    );
  }
}