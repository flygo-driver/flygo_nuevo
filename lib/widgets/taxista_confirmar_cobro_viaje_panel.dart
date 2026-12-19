import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/taxista_recibo_pendiente_store.dart';
import 'package:flygo_nuevo/servicios/corporativo_taxista_service.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';
import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';

/// Botones del conductor en la factura: confirmar efectivo o transferencia recibida.
class TaxistaConfirmarCobroViajePanel extends StatelessWidget {
  const TaxistaConfirmarCobroViajePanel({
    super.key,
    required this.viajeId,
    required this.metodoPagoFallback,
  });

  final String viajeId;
  final String metodoPagoFallback;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('viajes')
          .doc(viajeId)
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData || !snap.data!.exists) {
          return const SizedBox.shrink();
        }
        final data = snap.data!.data() ?? const <String, dynamic>{};
        if (CorporativoTaxistaService.esViajeCorporativoDoc(data)) {
          return const SizedBox.shrink();
        }

        final String metodo = (data['metodoPago']?.toString().isNotEmpty == true
                ? data['metodoPago'].toString()
                : metodoPagoFallback)
            .toString();

        final bool pendienteCobro =
            MetodoPagoViaje.taxistaDebeResolverCobroEnFactura(data);

        final Widget contenido = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (MetodoPagoViaje.esEfectivo(metodo)) ...[
              if (MetodoPagoViaje.cambioDesdeTarjetaAEfectivo(data))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Tarjeta fallida. Cobrá en efectivo al cliente y confirmá aquí '
                    'para liberar al pasajero.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                          color: Colors.orange.shade800,
                        ),
                  ),
                ),
              _ConfirmarEfectivoButton(
                viajeId: viajeId,
                confirmado:
                    MetodoPagoViaje.efectivoCobroConfirmadoPorConductor(data),
              ),
            ],
            if (MetodoPagoViaje.esTransferencia(metodo))
              _ConfirmarTransferenciaButton(
                viajeId: viajeId,
                data: data,
              ),
            if (pendienteCobro &&
                (MetodoPagoViaje.esEfectivo(metodo) ||
                    MetodoPagoViaje.esTransferencia(metodo))) ...[
              const SizedBox(height: 8),
              _ClienteNoPagoButton(viajeId: viajeId),
            ],
          ],
        );

        return PopScope(
          canPop: !pendienteCobro,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop || !pendienteCobro) return;
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              const SnackBar(
                content: Text(
                  'Confirmá el cobro o tocá «El cliente no pagó» para continuar.',
                ),
                duration: Duration(seconds: 3),
              ),
            );
          },
          child: contenido,
        );
      },
    );
  }
}

class _ClienteNoPagoButton extends StatefulWidget {
  const _ClienteNoPagoButton({required this.viajeId});

  final String viajeId;

  @override
  State<_ClienteNoPagoButton> createState() => _ClienteNoPagoButtonState();
}

class _ClienteNoPagoButtonState extends State<_ClienteNoPagoButton> {
  bool _enviando = false;

  Future<void> _registrar() async {
    if (_enviando) return;
    final bool confirmar = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('¿El cliente no pagó?'),
            content: const Text(
              'RAI registrará una incidencia de pago. Podrás seguir trabajando '
              'y operaciones revisará el caso.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Sí, registrar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmar || !mounted) return;

    setState(() => _enviando = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ViajesRepo.registrarImpagoPasajero(
        viajeId: widget.viajeId,
        motivo: 'Taxista: el cliente no pagó (factura post-viaje)',
      );
      ActiveTripService.liberarBloqueoCobroEfectivoTaxista();
      await TaxistaReciboPendienteStore.instance
          .marcarCobroManualResuelto(widget.viajeId);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Incidencia registrada. Podés continuar.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo registrar: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _enviando ? null : _registrar,
      icon: const Icon(Icons.report_gmailerrorred_outlined),
      label: Text(_enviando ? 'Registrando…' : 'El cliente no pagó'),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.grey.shade700,
        side: BorderSide(color: Colors.grey.shade500),
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}

class _ConfirmarEfectivoButton extends StatefulWidget {
  const _ConfirmarEfectivoButton({
    required this.viajeId,
    required this.confirmado,
  });

  final String viajeId;
  final bool confirmado;

  @override
  State<_ConfirmarEfectivoButton> createState() =>
      _ConfirmarEfectivoButtonState();
}

class _ConfirmarEfectivoButtonState extends State<_ConfirmarEfectivoButton> {
  bool _enviando = false;

  Future<void> _confirmar() async {
    if (_enviando) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _enviando = true);
    try {
      await ViajesRepo.confirmarCobroEfectivoPorTaxista(viajeId: widget.viajeId);
      ActiveTripService.liberarBloqueoCobroEfectivoTaxista();
      await TaxistaReciboPendienteStore.instance
          .marcarCobroManualResuelto(widget.viajeId);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Cobro en efectivo registrado.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo registrar el cobro: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.confirmado) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.green.shade400),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.payments_rounded, color: Colors.greenAccent, size: 20),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Cobro en efectivo confirmado. El cliente ya no verá pendiente.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.greenAccent,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _enviando ? null : _confirmar,
          icon: _enviando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.payments_rounded),
          label: Text(
            _enviando ? 'Registrando…' : 'Ya cobré en efectivo',
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green.shade700,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
    );
  }
}

class _ConfirmarTransferenciaButton extends StatefulWidget {
  const _ConfirmarTransferenciaButton({
    required this.viajeId,
    required this.data,
  });

  final String viajeId;
  final Map<String, dynamic> data;

  @override
  State<_ConfirmarTransferenciaButton> createState() =>
      _ConfirmarTransferenciaButtonState();
}

class _ConfirmarTransferenciaButtonState
    extends State<_ConfirmarTransferenciaButton> {
  bool _enviando = false;

  Future<void> _confirmar() async {
    if (_enviando) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _enviando = true);
    try {
      await ViajesRepo.confirmarTransferenciaPorTaxista(viajeId: widget.viajeId);
      ActiveTripService.liberarBloqueoCobroEfectivoTaxista();
      await TaxistaReciboPendienteStore.instance
          .marcarCobroManualResuelto(widget.viajeId);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Transferencia confirmada.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo confirmar: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (MetodoPagoViaje.transferenciaCobroConfirmado(widget.data)) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.green.shade400),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.verified, color: Colors.greenAccent, size: 18),
              SizedBox(width: 8),
              Text(
                'Transferencia confirmada',
                style: TextStyle(
                  color: Colors.greenAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final String comprobante =
        (widget.data['comprobanteTransferenciaUrl'] ?? '').toString().trim();
    if (comprobante.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          'Cuando el cliente suba el comprobante de transferencia, podrás '
          'tocar «Confirmar pago recibido».',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _enviando ? null : _confirmar,
          icon: _enviando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_circle_outline),
          label: Text(
            _enviando ? 'Confirmando…' : 'Confirmar pago recibido',
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green.shade700,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
    );
  }
}