import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/navegacion/post_viaje_taxista_nav.dart';
import 'package:flygo_nuevo/servicios/taxista_recibo_pendiente_store.dart';
import 'package:flygo_nuevo/utils/calculos/estados.dart';

/// Banner en pool: reabre factura + post-viaje del último servicio no cerrado.
class TaxistaReciboPendienteBanner extends StatefulWidget {
  const TaxistaReciboPendienteBanner({super.key});

  @override
  State<TaxistaReciboPendienteBanner> createState() =>
      _TaxistaReciboPendienteBannerState();
}

class _TaxistaReciboPendienteBannerState
    extends State<TaxistaReciboPendienteBanner> {
  final TaxistaReciboPendienteStore _store =
      TaxistaReciboPendienteStore.instance;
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

  Future<void> _abrirComprobante(TaxistaReciboPendiente pending) async {
    if (_abriendo) return;
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty) return;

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
        if (d != null) {
          final String st =
              EstadosViaje.normalizar((d['estado'] ?? '').toString());
          final bool ok = d['completado'] == true ||
              st == EstadosViaje.completado;
          if (!ok) {
            await _store.clear(viajeId: pending.viajeId);
            return;
          }
          semilla = Map<String, dynamic>.from(d);
        }
      } catch (_) {}

      if (!mounted) return;
      await PostViajeTaxistaNav.abrirFacturaYFlujo(
        context: context,
        viajeId: pending.viajeId,
        uidTaxista: uid.trim(),
        viajeDataSemilla: semilla,
        evitarOverlayViajeEnCurso: true,
        forzarApertura: true,
      );
      if (PostViajeTaxistaNav.flujoPostViajeCompletadoEnSesion(
        pending.viajeId,
      )) {
        await _store.clear(viajeId: pending.viajeId);
      }
    } finally {
      if (mounted) setState(() => _abriendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final TaxistaReciboPendiente? pending = _store.pending;
    if (pending == null) return const SizedBox.shrink();

    final int n = _store.pendingCount;
    final String titulo = n > 1
        ? 'Comprobantes pendientes ($n)'
        : 'Ver comprobante del viaje';
    final String subtitulo = n > 1
        ? 'Hay viajes sin cerrar comisión/cobro. Tocá para el más antiguo.'
        : ((pending.destino != null && pending.destino!.isNotEmpty)
            ? 'Servicio a ${pending.destino}'
            : 'Tocá para ver comprobante y comisión');

    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: <Color>[Color(0xFF1B5E20), Color(0xFF388E3C)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF1B5E20).withValues(alpha: 0.35),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: InkWell(
          onTap: _abriendo ? null : () => _abrirComprobante(pending),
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
                      Text(
                        titulo,
                        style: const TextStyle(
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