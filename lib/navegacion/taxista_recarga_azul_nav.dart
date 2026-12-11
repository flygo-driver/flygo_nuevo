import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/navegacion/taxista_finanzas_nav.dart';
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/servicios/pagos/azul_payment_service.dart';
import 'package:flygo_nuevo/servicios/pagos_taxista_repo.dart';
import 'package:flygo_nuevo/servicios/rai_modo_sesion_service.dart';
import 'package:flygo_nuevo/widgets/shell_tab_nav.dart';

/// Navegación coherente al volver de AZUL (recarga prepago taxista).
abstract final class TaxistaRecargaAzulNav {
  TaxistaRecargaAzulNav._();

  static bool recargaCapturada(Map<String, dynamic> res) {
    return res['captured'] == true ||
        res['estado']?.toString().toLowerCase() == 'pagado';
  }

  static bool desbloqueadoSegunVerify(Map<String, dynamic> res) {
    final raw = res['desbloqueado'];
    if (raw is bool) return raw;
    return recargaCapturada(res);
  }

  static Future<bool> _puedeOperarPrepagoTrasSync(String uid) async {
    await PagosTaxistaRepo.sincronizarBloqueoOperativo(uid);
    final results = await Future.wait<Object?>([
      FirebaseFirestore.instance.collection('usuarios').doc(uid).get(),
      FirebaseFirestore.instance.collection('billeteras_taxista').doc(uid).get(),
      PagosTaxistaRepo.tieneDeudaSemanalVencida(uid),
    ]);
    final uSnap = results[0] as DocumentSnapshot<Map<String, dynamic>>;
    final bSnap = results[1] as DocumentSnapshot<Map<String, dynamic>>;
    final deudaSemanal = results[2] as bool;
    if (deudaSemanal) return false;
    return PagosTaxistaRepo.puedeOperarPrepagoDesdeSnapshots(
      usuarioData: uSnap.data(),
      billeData: bSnap.data(),
    );
  }

  static void _snack(
    BuildContext? context, {
    required String texto,
    bool exito = false,
  }) {
    if (context == null || !context.mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: exito ? Colors.green : Colors.orange,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  /// Tras verify/sync: pool si prepago OK; si no, Mis pagos (sin remontar shell).
  static Future<void> retomarTrasRecargaAzul({
    Map<String, dynamic>? verifyRes,
    String? recargaId,
    BuildContext? snackContext,
    bool yaEnMisPagos = false,
  }) async {
    final String uid = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    if (uid.isNotEmpty) {
      await RaiModoSesionService.activarModoConductor(uid);
    }
    Map<String, dynamic>? res = verifyRes;

    if (recargaId != null && recargaId.trim().isNotEmpty && res == null) {
      try {
        res = await AzulPaymentService.verifyRecargaTaxista(
          recargaId: recargaId.trim(),
        );
      } catch (_) {
        res = null;
      }
    }

    final bool captured = res != null && recargaCapturada(res);
    if (captured && recargaId != null && recargaId.trim().isNotEmpty) {
      AzulPaymentService.limpiarRecargaPagoEnCurso(recargaId.trim());
    }

    bool puedeOperar = false;
    if (uid.isNotEmpty) {
      puedeOperar = await _puedeOperarPrepagoTrasSync(uid);
      if (!puedeOperar && res != null && desbloqueadoSegunVerify(res)) {
        puedeOperar = await _puedeOperarPrepagoTrasSync(uid);
      }
    }

    final NavigatorState? nav = NavigationService.navigatorKey.currentState;
    if (nav == null || !nav.mounted) return;
    final BuildContext ctxSnack = snackContext ?? nav.context;

    if (puedeOperar) {
      if (nav.canPop()) {
        nav.popUntil((Route<dynamic> route) => route.isFirst);
      } else {
        await nav.pushNamedAndRemoveUntil('/taxista_entry', (_) => false);
      }
      ShellTabController.taxistaIrARecibir();
      ActiveTripService.notificarRebuildShell();
      _snack(
        ctxSnack,
        texto:
            'Recarga confirmada. Ya podés tomar viajes en el pool.',
        exito: true,
      );
      return;
    }

    if (captured) {
      _snack(
        ctxSnack,
        texto:
            'Recarga acreditada. Si el pool sigue cerrado, revisá saldo y comisión pendiente en Mis pagos.',
      );
    } else if (recargaId != null && recargaId.trim().isNotEmpty) {
      _snack(
        ctxSnack,
        texto:
            'AZUL está confirmando el pago. Revisá Mis pagos en unos segundos.',
      );
    }

    if (!yaEnMisPagos) {
      await TaxistaFinanzasNav.abrirMisPagos(
        nav.context,
        scrollToRecargaSection: !captured,
      );
    }
  }
}