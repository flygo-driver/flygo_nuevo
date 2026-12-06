import 'package:flutter/material.dart';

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

  /// `true` = no abrir pasarela AZUL (flag remoto apagado).
  static bool get bloqueado =>
      !FinanceConfigService.pagosConTarjetaAzulHabilitados;

  /// Muestra la opción Tarjeta en UI aunque el cobro aún no esté activo.
  static bool get mostrarOpcionTarjeta => true;

  /// Cobro real AZUL solo con flag remoto ON.
  static bool get cobroHabilitado =>
      FinanceConfigService.pagosConTarjetaAzulHabilitados;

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
    if (cobroHabilitado) return true;
    await avisarEnDesarrollo(context);
    return false;
  }
}
