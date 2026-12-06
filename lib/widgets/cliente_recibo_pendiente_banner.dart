import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/comun/factura_viaje.dart';
import 'package:flygo_nuevo/servicios/cliente_recibo_pendiente_store.dart';
import 'package:flygo_nuevo/servicios/corporativo_taxista_service.dart';

/// Banner «Ver recibo del viaje» cuando el cierre post-viaje no terminó en servidor.
class ClienteReciboPendienteBanner extends StatefulWidget {
  const ClienteReciboPendienteBanner({super.key});

  @override
  State<ClienteReciboPendienteBanner> createState() =>
      _ClienteReciboPendienteBannerState();
}

class _ClienteReciboPendienteBannerState
    extends State<ClienteReciboPendienteBanner> {
  final ClienteReciboPendienteStore _store = ClienteReciboPendienteStore.instance;
  bool _abriendo = false;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onStore);
    unawaited(_store.hydrate());
  }

  @override
  void dispose() {
    _store.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  Future<void> _abrirRecibo(ClienteReciboPendiente pending) async {
    if (_abriendo) return;
    setState(() => _abriendo = true);
    try {
      Map<String, dynamic>? semilla;
      try {
        final DocumentSnapshot<Map<String, dynamic>> snap =
            await FirebaseFirestore.instance
                .collection('viajes')
                .doc(pending.viajeId)
                .get();
        final Map<String, dynamic>? d = snap.data();
        if (d != null && !CorporativoTaxistaService.debeOcultarEnAppCliente(d)) {
          semilla = Map<String, dynamic>.from(d);
        }
      } catch (_) {}

      if (!mounted) return;
      await FacturaViaje.mostrar(
        context,
        viajeId: pending.viajeId,
        role: 'cliente',
        viajeDataSemilla: semilla,
      );
      await _store.clear(viajeId: pending.viajeId);
    } finally {
      if (mounted) setState(() => _abriendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ClienteReciboPendiente? pending = _store.pending;
    if (pending == null) return const SizedBox.shrink();

    final String subtitulo = (pending.destino != null && pending.destino!.isNotEmpty)
        ? 'Viaje a ${pending.destino}'
        : 'Tocá para abrir tu comprobante RAI';

    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: <Color>[Color(0xFF5D4037), Color(0xFF8D6E63)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF5D4037).withValues(alpha: 0.35),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: InkWell(
          onTap: _abriendo ? null : () => _abrirRecibo(pending),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: <Widget>[
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _abriendo
                      ? const Padding(
                          padding: EdgeInsets.all(10),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white70,
                          ),
                        )
                      : const Icon(
                          Icons.receipt_long_rounded,
                          color: Colors.white,
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'Ver recibo del viaje',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitulo,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
