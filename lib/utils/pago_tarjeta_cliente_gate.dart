import 'package:flutter/material.dart';

import 'package:flygo_nuevo/servicios/azul_acceso_service.dart';
import 'package:flygo_nuevo/servicios/finance_config_service.dart';

/// Control de UI/cobro tarjeta AZUL según `config/finance` (sin tocar callables AZUL).
abstract final class PagoTarjetaClienteGate {
  PagoTarjetaClienteGate._();

  static const String tituloNoDisponible = 'Tarjeta no disponible';
  static const String mensajeNoDisponible =
      'El pago con tarjeta no está activo en este momento. '
      'Podés usar efectivo o transferencia bancaria.';

  /// Alias legacy (`mensajeNoDisponible`).
  static String get mensaje => mensajeNoDisponible;

  /// `true` = no abrir pasarela AZUL (flag remoto apagado y sin usuario validación).
  static bool get bloqueado => !cobroHabilitado;

  /// Muestra la opción Tarjeta en UI aunque el cobro aún no esté activo.
  static bool get mostrarOpcionTarjeta => true;

  /// Cobro real AZUL: flag global ON o usuario de validación E-Commerce.
  static bool get cobroHabilitado =>
      AzulAccesoService.pagosViajeHabilitadosParaSesionActual();

  static String get subtituloOpcionInactiva =>
      'Disponible pronto — usá efectivo o transferencia';

  static Future<void> avisarEnDesarrollo(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(tituloNoDisponible),
        content: const Text(mensajeNoDisponible),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  /// `true` si puede continuar con tarjeta (cobro o cambio de método).
  static Future<bool> permitirAccionTarjeta(BuildContext context) async {
    await AzulAccesoService.ensureStarted();
    if (cobroHabilitado) return true;
    await avisarEnDesarrollo(context);
    return false;
  }
}
