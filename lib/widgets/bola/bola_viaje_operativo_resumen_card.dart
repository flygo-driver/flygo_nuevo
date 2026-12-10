import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flygo_nuevo/pantallas/comun/bola_pueblo_visual.dart';
import 'package:flygo_nuevo/utils/chat_viaje_nav.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';
import 'package:flygo_nuevo/widgets/metodo_pago_visual_badge.dart';
import 'package:url_launcher/url_launcher.dart';

/// Contacto, pago y vehículo visibles en Mi viaje Bola (cliente o taxista).
class BolaViajeOperativoResumenCard extends StatelessWidget {
  const BolaViajeOperativoResumenCard({
    super.key,
    required this.esTaxistaEnSesion,
    required this.uidOtroParticipante,
    required this.nombreOtroFallback,
    required this.metodoPago,
    required this.montoRd,
    required this.viajeEspejoId,
    this.placaOtroFallback = '',
  });

  final bool esTaxistaEnSesion;
  final String uidOtroParticipante;
  final String nombreOtroFallback;
  final String metodoPago;
  final double montoRd;
  final String viajeEspejoId;
  final String placaOtroFallback;

  static String _telefonoDesdeDoc(Map<String, dynamic> m) {
    for (final String k in <String>[
      'telefono',
      'telefonoE164',
      'phone',
      'celular',
      'telefonoMovil',
      'whatsapp',
    ]) {
      final String v = (m[k] ?? '').toString().trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  static String _nombreDesdeDoc(
    Map<String, dynamic> m,
    String fallback, {
    required bool esTaxista,
  }) {
    final String f = fallback.trim();
    if (f.isNotEmpty) return f;
    for (final String k in <String>['nombre', 'displayName', 'nombreCompleto']) {
      final String v = (m[k] ?? '').toString().trim();
      if (v.isNotEmpty) return v;
    }
    return esTaxista ? 'Pasajero' : 'Conductor';
  }

  Future<void> _llamar(BuildContext context, String tel) async {
    final String digits = tel.replaceAll(RegExp(r'[^\d+]+'), '');
    if (digits.isEmpty) return;
    final Uri uri = Uri.parse(digits.startsWith('+') ? 'tel:$digits' : 'tel:$digits');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el marcador.')),
      );
    }
  }

  Future<void> _abrirChat(
    BuildContext context, {
    required String otroUid,
    required String otroNombre,
  }) async {
    final String miUid =
        (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    await ChatViajeNav.abrir(
      context: context,
      miUid: miUid,
      otroUid: otroUid,
      otroNombre: otroNombre,
      viajeId: viajeEspejoId.trim().isEmpty ? null : viajeEspejoId.trim(),
      tituloCompacto: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final String uidOtro = uidOtroParticipante.trim();
    if (uidOtro.isEmpty) return const SizedBox.shrink();

    final BolaPuebloColors c = BolaPuebloColors.of(context);
    final MetodoPagoVisualTheme pagoTema =
        MetodoPagoVisualTheme.deMetodo(metodoPago);
    final String rolEtiqueta =
        esTaxistaEnSesion ? 'PASAJERO' : 'TU CONDUCTOR';

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('usuarios')
          .doc(uidOtro)
          .snapshots(),
      builder: (context, snap) {
        final Map<String, dynamic> ud =
            snap.data?.data() ?? const <String, dynamic>{};
        final String nombre = _nombreDesdeDoc(
          ud,
          nombreOtroFallback,
          esTaxista: esTaxistaEnSesion,
        );
        final String telefono = _telefonoDesdeDoc(ud);
        final String? fotoUrl = ud['fotoUrl']?.toString().trim();
        final String placa = esTaxistaEnSesion
            ? ''
            : (placaOtroFallback.trim().isNotEmpty
                ? placaOtroFallback.trim()
                : (ud['placa'] ?? '').toString().trim());
        final String vehiculo = esTaxistaEnSesion
            ? ''
            : <String>[
                (ud['tipoVehiculo'] ?? '').toString().trim(),
                (ud['marca'] ?? ud['vehiculoMarca'] ?? '').toString().trim(),
                (ud['modelo'] ?? ud['vehiculoModelo'] ?? '').toString().trim(),
              ].where((s) => s.isNotEmpty).join(' · ');

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            color: c.surfaceRaised.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(BolaPuebloUi.radiusCard),
            border: Border.all(color: c.outlineSoft.withValues(alpha: 0.5)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: c.isDark ? 0.25 : 0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color:
                          BolaPuebloTheme.accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      rolEtiqueta,
                      style: TextStyle(
                        color: BolaPuebloTheme.accent,
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  _PagoResumenChip(
                    tema: pagoTema,
                    metodoPago: metodoPago,
                    montoRd: montoRd,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: c.outlineSoft.withValues(alpha: 0.25),
                    backgroundImage:
                        fotoUrl != null && fotoUrl.isNotEmpty
                            ? NetworkImage(fotoUrl)
                            : null,
                    child: fotoUrl == null || fotoUrl.isEmpty
                        ? Icon(
                            esTaxistaEnSesion
                                ? Icons.person_rounded
                                : Icons.local_taxi_rounded,
                            color: c.onSurface,
                            size: 28,
                          )
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nombre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.onSurface,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        if (placa.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.pin_rounded,
                                size: 16,
                                color: c.onMuted,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                placa.toUpperCase(),
                                style: TextStyle(
                                  color: c.onSurface,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (vehiculo.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              vehiculo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.onMuted,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (telefono.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              telefono,
                              style: TextStyle(
                                color: c.onMuted,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: telefono.isEmpty
                          ? null
                          : () => _llamar(context, telefono),
                      style: FilledButton.styleFrom(
                        backgroundColor: BolaPuebloTheme.accent,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.phone_rounded, size: 20),
                      label: const Text(
                        'Llamar',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _abrirChat(
                        context,
                        otroUid: uidOtro,
                        otroNombre: nombre,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.onSurface,
                        side: BorderSide(
                          color: c.outlineSoft.withValues(alpha: 0.65),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.chat_bubble_rounded, size: 20),
                      label: const Text(
                        'Mensaje',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PagoResumenChip extends StatelessWidget {
  const _PagoResumenChip({
    required this.tema,
    required this.metodoPago,
    required this.montoRd,
  });

  final MetodoPagoVisualTheme tema;
  final String metodoPago;
  final double montoRd;

  @override
  Widget build(BuildContext context) {
    final String montoTxt = montoRd > 0
        ? FormatosMoneda.rd(montoRd)
        : '—';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tema.accentDeep.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.accent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(tema.icon, color: tema.accent, size: 14),
              const SizedBox(width: 4),
              Text(
                MetodoPagoViaje.etiquetaDocumento(metodoPago),
                style: TextStyle(
                  color: tema.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          Text(
            montoTxt,
            style: TextStyle(
              color: tema.accent,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}