import 'package:flutter/material.dart';

import 'package:flygo_nuevo/modelo/viaje.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
import 'package:flygo_nuevo/widgets/metodo_pago_visual_badge.dart';
import 'package:flygo_nuevo/widgets/tarjeta_pago_estado_viaje.dart';

enum TaxistaFlujoCompactPanelModo {
  pickup,
  pinAbordo,
  rutaDestino,
}

/// Cuerpo corto del sheet cuando las acciones principales van en el hero del mapa.
class TaxistaViajeFlujoCompactPanel extends StatelessWidget {
  const TaxistaViajeFlujoCompactPanel({
    super.key,
    required this.modo,
    required this.viaje,
    this.distanciaDestinoTexto,
    this.mostrarEstadoTarjeta = true,
  });

  final TaxistaFlujoCompactPanelModo modo;
  final Viaje viaje;
  final String? distanciaDestinoTexto;
  final bool mostrarEstadoTarjeta;

  @override
  Widget build(BuildContext context) {
    final MetodoPagoVisualTheme pago =
        MetodoPagoVisualTheme.deMetodo(viaje.metodoPago);
    final double precio =
        viaje.precioFinal > 0 ? viaje.precioFinal : viaje.precio;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(pago.icon, color: pago.accent, size: 18),
            const SizedBox(width: 6),
            Text(
              pago.label,
              style: TextStyle(
                color: pago.accent,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
            const Spacer(),
            Text(
              FormatosMoneda.rd(precio),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ],
        ),
        if (mostrarEstadoTarjeta) ...<Widget>[
          const SizedBox(height: 8),
          TarjetaPagoEstadoTaxistaBanner(
            viajeId: viaje.id,
            metodoPagoFallback: viaje.metodoPago,
          ),
        ],
        const SizedBox(height: 8),
        Text(
          _hint(modo, distanciaDestinoTexto),
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.45),
            fontSize: 11,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  String _hint(TaxistaFlujoCompactPanelModo m, String? dist) {
    switch (m) {
      case TaxistaFlujoCompactPanelModo.pickup:
        return 'Arriba: cliente y navegación. Deslizá el sheet para más detalles.';
      case TaxistaFlujoCompactPanelModo.pinAbordo:
        return 'El PIN y la verificación están arriba. Acá solo pago y estado de tarjeta.';
      case TaxistaFlujoCompactPanelModo.rutaDestino:
        if (dist != null && dist.isNotEmpty) {
          return '$dist · Navegá con el botón arriba. Deslizá para finalizar y cobrar.';
        }
        return 'Navegá con el botón arriba. Deslizá para finalizar, chat y cobro.';
    }
  }
}