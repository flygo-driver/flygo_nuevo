import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/servicios/cliente_programar_entrada_perf.dart';
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';
import 'package:flygo_nuevo/utils/bola_ahorro_pool_isolation.dart';
import 'package:flygo_nuevo/utils/viaje_pool_taxista_gate.dart';

/// Evita pedir/programar otro viaje mientras hay uno operativo (home, cotización, cambio de perfil).
abstract final class ClienteViajeActivoGate {
  ClienteViajeActivoGate._();

  /// Tras «Volver a RAI» / pausa temporal en home (no sustituye viaje operativo en servidor).
  static bool get debeBloquearFlujosNuevoViaje =>
      ActiveTripService.debeForzarInicioClienteShell;

  static bool _sesionIndicaViajeOperativo() {
    if (ActiveTripService.clienteShellMantenerEntradaViajePeseAStreamInactivo()) {
      return true;
    }
    if (ActiveTripService.debeMantenerOverlayViajeEnShell &&
        ActiveTripService.viajeOperativoClienteConocido.trim().isNotEmpty) {
      return true;
    }
    return false;
  }

  /// Entrada al tablero Bola Ahorro: no usa flags de sesión del viaje pool ni
  /// «Volver a RAI»; solo bloquea si hay un viaje **normal** operativo en Firestore.
  static Future<bool> intentarEntrarTableroBola(BuildContext context) async {
    if (!context.mounted) return false;

    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty) return true;

    if (!BolaAhorroPoolIsolation.activo) {
      return intentarFlujoNuevoViaje(context);
    }

    final String u = uid.trim();

    bool bloqueaPorDoc(Map<String, dynamic> data) {
      if (ViajePoolTaxistaGate.esViajeEspejoBolaParaFlujo(data)) {
        return false;
      }
      return ViajePoolTaxistaGate.clienteViajeExistenteBloqueaNuevoPedido(
        data,
        u,
        nuevoEsAhora: true,
      );
    }

    final String conocido = ActiveTripService.viajeOperativoClienteConocido.trim();
    if (conocido.isNotEmpty &&
        !ActiveTripService.viajeClienteDescartadoEnSesion(conocido) &&
        !ActiveTripService.flujoPostViajeClienteBloquea(conocido)) {
      final Map<String, dynamic>? peek =
          ActiveTripService.peekResumenViajeCliente(conocido);
      if (peek != null && bloqueaPorDoc(peek)) {
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Tenés un viaje RAI en curso. Finalizalo o cancelalo antes de '
              'usar Bola Ahorro.',
            ),
          ),
        );
        return false;
      }
    }

    try {
      final Future<DocumentSnapshot<Map<String, dynamic>>?> fs =
          ViajesRepo.viajeOperativoClienteQueBloqueaNuevoPedido(
        uidCliente: u,
        nuevoEsAhora: true,
      );
      final DocumentSnapshot<Map<String, dynamic>>? doc =
          BolaAhorroPoolIsolation.activo
              ? await fs.timeout(
                  const Duration(milliseconds: 1600),
                  onTimeout: () => null,
                )
              : await fs;
      if (doc != null) {
        final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
        if (bloqueaPorDoc(data)) {
          if (!context.mounted) return false;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Tenés un viaje RAI en curso. Finalizalo o cancelalo antes de '
                'usar Bola Ahorro.',
              ),
            ),
          );
          return false;
        }
      }
    } catch (_) {
      // Si Firestore falla, no impedir Bola por flags de sesión pool.
    }

    return true;
  }

  /// `true` si puede abrir Programar / otro flujo nuevo; `false` si bloqueó y retomó viaje.
  static Future<bool> intentarFlujoNuevoViaje(BuildContext context) async {
    if (!context.mounted) return false;

    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty) return true;

    if (_sesionIndicaViajeOperativo()) {
      ClienteProgramarEntradaPerf.marca('gate_sesion_operativo');
      await ActiveTripService.retomarViajeOperativoClienteTrasBloqueoCreacion(
        uid,
      );
      return false;
    }

    if (debeBloquearFlujosNuevoViaje) {
      ClienteProgramarEntradaPerf.marca('gate_dialogo_reanudar');
      final bool? retomar = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          icon: const Icon(Icons.local_taxi_rounded, color: Color(0xFF1B5E20)),
          title: const Text('Tenés un viaje en curso'),
          content: const Text(
            'No podés buscar otro conductor ni pedir un viaje nuevo '
            'mientras tu viaje actual sigue activo.\n\n'
            'Retomá tu viaje para seguir el recorrido o pagar con tarjeta.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Quedarme aquí'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Retomar viaje'),
            ),
          ],
        ),
      );
      if (retomar == true) {
        NavigationService.retomarViajeActivoCliente();
      }
      return false;
    }

    ClienteProgramarEntradaPerf.marca('gate_antes_firestore');
    final bool impide =
        await ActiveTripService.clienteViajeActivoImpideNuevoPedido(
      uid,
      nuevoEsAhora: true,
      soloEnlaceRapido: true,
    );
    ClienteProgramarEntradaPerf.marca('gate_despues_firestore');
    if (!impide) return true;

    if (!context.mounted) return false;
    if (!ActiveTripService.clienteDebeOmitirSnackViajeActivoDuplicado()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(kMsgClienteYaTieneViajeActivo)),
      );
    }
    await ActiveTripService.retomarViajeOperativoClienteTrasBloqueoCreacion(uid);
    return false;
  }
}