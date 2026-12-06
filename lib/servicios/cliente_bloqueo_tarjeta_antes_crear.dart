import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/servicios/cliente_cobro_tarjeta_pendiente_service.dart';
import 'package:flygo_nuevo/servicios/cliente_deuda_tarjeta_regularizar.dart';
import 'package:flygo_nuevo/widgets/cliente_tarjeta_pendiente_sheet.dart';

/// Antes de [crearViajePendiente]: tarjeta pendiente en viaje anterior.
abstract final class ClienteBloqueoTarjetaAntesCrear {
  ClienteBloqueoTarjetaAntesCrear._();

  /// `true` si puede seguir con la confirmación; `false` si se abortó o sigue bloqueado.
  static Future<bool> puedeContinuarCreandoViaje({
    required BuildContext context,
    required String uid,
    required String metodoPagoCategoria,
  }) async {
    if (!await ClienteCobroTarjetaPendienteService.usuarioTieneBloqueoTarjeta(
      uid: uid,
    )) {
      return true;
    }

    final String? viajeDeuda =
        await ClienteCobroTarjetaPendienteService.resolverViajeIdTarjetaPendiente(
      uid: uid,
    );

    final String cat = metodoPagoCategoria.trim().toLowerCase();
    if (cat == 'efectivo' &&
        viajeDeuda != null &&
        viajeDeuda.isNotEmpty &&
        context.mounted) {
      final bool? confirmar = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('Viaje anterior sin cobrar'),
          content: const Text(
            'Tu último viaje quedó con tarjeta pendiente. Si no tienes saldo, '
            'podés cambiar ese viaje a efectivo (pagás al conductor) y pedir uno nuevo.\n\n'
            '¿Cambiar el viaje anterior a efectivo?',
            style: TextStyle(height: 1.35),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Ver opciones'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sí, pagar en efectivo'),
            ),
          ],
        ),
      );
      if (confirmar == true && context.mounted) {
        try {
          await ClienteDeudaTarjetaRegularizar.cambiarPendienteAEfectivo(
            viajeId: viajeDeuda,
          );
          if (!context.mounted) return false;
          final bool sigueBloqueado =
              await ClienteCobroTarjetaPendienteService.usuarioTieneBloqueoTarjeta(
            uid: uid,
          );
          if (!sigueBloqueado) {
            if (!context.mounted) return true;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Listo: el viaje anterior quedó en efectivo. Podés confirmar este viaje.',
                ),
                backgroundColor: Colors.green,
              ),
            );
            return true;
          }
        } on FirebaseFunctionsException catch (e) {
          if (context.mounted) {
            final String msg = (e.message?.trim().isNotEmpty ?? false)
                ? e.message!.trim()
                : 'No se pudo cambiar a efectivo. Revisá la conexión.';
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(msg), backgroundColor: Colors.red),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  e is StateError ? e.message : 'No se pudo cambiar a efectivo.',
                ),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      }
    }

    if (context.mounted) {
      await ClienteTarjetaPendienteSheet.mostrar(
        context,
        viajeId: viajeDeuda,
      );
    }
    return false;
  }
}