import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/comun/bola_pueblo_viaje_activo_page.dart';
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/bola_modo_operativo_policy.dart';
import 'package:flygo_nuevo/servicios/bola_nav_coordination_guard.dart';
import 'package:flygo_nuevo/servicios/bola_pueblo_repo.dart';
import 'package:flygo_nuevo/servicios/cliente_entrada_viaje_curso_coordinator.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';

/// Única entrada de navegación operativa Bola (shell, tablero, post-acuerdo).
abstract final class BolaEntradaViajeCoordinator {
  BolaEntradaViajeCoordinator._();

  static void _log(String msg) {
    if (kDebugMode) {
      debugPrint('[BOLA_NAV] $msg');
    }
  }

  static Future<Map<String, dynamic>?> _cargarViajeEspejo(
    Map<String, dynamic> bolaDoc,
    String bolaId,
  ) async {
    String viajeId = (bolaDoc['viajeEspejoId'] ?? '').toString().trim();
    if (viajeId.isEmpty) {
      final QuerySnapshot<Map<String, dynamic>> q = await FirebaseFirestore
          .instance
          .collection('viajes')
          .where('bolaPuebloId', isEqualTo: bolaId.trim())
          .limit(1)
          .get();
      if (q.docs.isNotEmpty) {
        viajeId = q.docs.first.id;
      }
    }
    if (viajeId.isEmpty) return null;
    final DocumentSnapshot<Map<String, dynamic>> snap =
        await FirebaseFirestore.instance.collection('viajes').doc(viajeId).get();
    if (!snap.exists) return null;
    return snap.data();
  }

  /// Resuelve docs en Firestore y navega.
  static Future<void> navegarPorBolaId({
    required String bolaId,
    NavigatorState? preNav,
    BuildContext? context,
    bool desdeAccionUsuario = false,
    Map<String, dynamic>? bolaDocHint,
    Map<String, dynamic>? viajeDocHint,
  }) async {
    final String bid = bolaId.trim();
    if (bid.isEmpty) return;

    Map<String, dynamic> bolaDoc = bolaDocHint ?? <String, dynamic>{};
    if (bolaDoc.isEmpty) {
      final DocumentSnapshot<Map<String, dynamic>> bolaSnap =
          await FirebaseFirestore.instance
              .collection('bolas_pueblo')
              .doc(bid)
              .get();
      if (!bolaSnap.exists) {
        _log('navegarPorBolaId: bola inexistente $bid');
        await navegar(
          modo: BolaModoOperativo.bloqueado,
          bolaId: bid,
          esTaxista: false,
          preNav: preNav,
          context: context,
          desdeAccionUsuario: desdeAccionUsuario,
        );
        return;
      }
      bolaDoc = bolaSnap.data() ?? <String, dynamic>{};
    }

    Map<String, dynamic>? viajeDoc = viajeDocHint;
    viajeDoc ??= await _cargarViajeEspejo(bolaDoc, bid);

    final String uid = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    final String uidTx = (bolaDoc['uidTaxista'] ?? '').toString().trim();
    final bool esTaxista = uid.isNotEmpty && uid == uidTx;

    final BolaModoOperativo modo =
        BolaModoOperativoPolicy.resolver(bolaDoc: bolaDoc, viajeDoc: viajeDoc);
    _log('navegarPorBolaId bola=$bid modo=$modo esTaxista=$esTaxista');

    await navegar(
      modo: modo,
      bolaId: bid,
      esTaxista: esTaxista,
      preNav: preNav,
      context: context,
      desdeAccionUsuario: desdeAccionUsuario,
    );
  }

  static Future<void> navegar({
    required BolaModoOperativo modo,
    required String bolaId,
    required bool esTaxista,
    NavigatorState? preNav,
    BuildContext? context,
    bool desdeAccionUsuario = false,
  }) async {
    NavigatorState? nav = preNav ?? NavigationService.navigatorKey.currentState;
    if ((nav == null || !nav.mounted) &&
        context != null &&
        context.mounted) {
      nav = Navigator.of(context, rootNavigator: true);
    }
    if (nav == null || !nav.mounted) return;

    if (desdeAccionUsuario) {
      unawaited(BolaPuebloRepo.reconciliarSesionBolaAtascada());
    } else if (modo == BolaModoOperativo.viajeEnCursoRai) {
      await BolaPuebloRepo.reconciliarSesionBolaAtascada();
    }

    switch (modo) {
      case BolaModoOperativo.tableroNegociacion:
        await NavigationService.clearAndGoBolaTablero(preNav: nav);
        ActiveTripService.notificarRebuildShell();
        return;
      case BolaModoOperativo.terminalBola:
        await NavigationService.clearAndGoPage(
          preNav: nav,
          page: BolaPuebloViajeActivoPage(bolaId: bolaId),
        );
        ActiveTripService.notificarRebuildShell();
        return;
      case BolaModoOperativo.bloqueado:
        if (context != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'El viaje Bola aún no está listo. Negociá en el tablero o '
                'reintentá en unos segundos.',
              ),
            ),
          );
        }
        await NavigationService.clearAndGoBolaTablero(preNav: nav);
        ActiveTripService.notificarRebuildShell();
        return;
      case BolaModoOperativo.viajeEnCursoRai:
        await _irViajeEnCursoRai(
          bolaId: bolaId,
          esTaxista: esTaxista,
          nav: nav,
          desdeAccionUsuario: desdeAccionUsuario,
        );
        return;
    }
  }

  static Future<void> _irViajeEnCursoRai({
    required String bolaId,
    required bool esTaxista,
    required NavigatorState nav,
    required bool desdeAccionUsuario,
  }) async {
    String? viajeId =
        await ViajesRepo.enlazarViajeEspejoBolaOperativo(bolaId: bolaId);
    if (viajeId == null || viajeId.trim().isEmpty) {
      try {
        final DocumentSnapshot<Map<String, dynamic>> bolaSnap =
            await FirebaseFirestore.instance
                .collection('bolas_pueblo')
                .doc(bolaId)
                .get();
        final String espejoEnBola =
            (bolaSnap.data()?['viajeEspejoId'] ?? '').toString().trim();
        if (espejoEnBola.isNotEmpty) {
          viajeId = espejoEnBola;
        }
      } catch (_) {}
    }
    if (viajeId == null || viajeId.trim().isEmpty) {
      _log('_irViajeEnCursoRai: sin espejo bola=$bolaId');
      await NavigationService.clearAndGoBolaTablero(preNav: nav);
      ActiveTripService.notificarRebuildShell();
      return;
    }

    if (!BolaNavCoordinationGuard.tryClaimOperativoNav(
      bolaId,
      force: desdeAccionUsuario,
    )) {
      return;
    }

    ActiveTripService.mantenerOverlayViajeEnShell(const Duration(seconds: 90));

    if (esTaxista) {
      ActiveTripService.bloquearShellTaxistaTrasAceptar(const Duration(seconds: 90));
      final String uid =
          (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
      if (uid.isNotEmpty) {
        await NavigationService.esperarViajeAsignadoAlTaxista(
          viajeId: viajeId,
          uidTaxista: uid,
          timeout: const Duration(seconds: 10),
        );
        await NavigationService.irAViajeEnCursoTaxistaTrasAceptar(
          viajeId: viajeId,
          uidTaxista: uid,
          preNav: nav,
        );
      } else {
        await NavigationService.clearAndGoViajeEnCursoTaxista(preNav: nav);
      }
      ActiveTripService.notificarRebuildShell();
      return;
    }

    final String uidCli = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    if (uidCli.isNotEmpty) {
      await NavigationService.esperarViajeEspejoBolaCliente(
        viajeId: viajeId,
        uidCliente: uidCli,
        timeout: const Duration(seconds: 10),
      );
    }
    final String viajeEspejoId = viajeId.trim();
    if (viajeEspejoId.isNotEmpty) {
      ClienteEntradaViajeCursoCoordinator.sembrarTrasCrearViaje(viajeEspejoId);
    }
    await NavigationService.clearAndGoViajeEnCursoCliente(
      preNav: nav,
      forzarReabrir: desdeAccionUsuario,
    );
    ActiveTripService.notificarRebuildShell();
  }
}