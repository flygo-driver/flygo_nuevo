import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/comun/bola_pueblo_viaje_activo_page.dart'
    show BolaPuebloViajeActivoPage;
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/bola_modo_operativo_policy.dart';
import 'package:flygo_nuevo/servicios/bola_nav_coordination_guard.dart';
import 'package:flygo_nuevo/servicios/bola_pueblo_repo.dart';
import 'package:flygo_nuevo/servicios/cliente_entrada_viaje_curso_coordinator.dart';
import 'package:flygo_nuevo/utils/calculos/estados.dart';
import 'package:flygo_nuevo/servicios/cliente_shell_nav_bridge.dart';
import 'package:flygo_nuevo/servicios/cliente_viaje_activo_gate.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/servicios/rai_local_read_cache.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';
import 'package:flygo_nuevo/shell/taxista_shell.dart';
import 'package:flygo_nuevo/utils/viaje_pool_taxista_gate.dart';
import 'package:flygo_nuevo/widgets/shell_tab_nav.dart';

/// Única entrada de navegación operativa Bola (shell, tablero, post-acuerdo).
abstract final class BolaEntradaViajeCoordinator {
  BolaEntradaViajeCoordinator._();

  static void _log(String msg) {
    if (kDebugMode) {
      debugPrint('[BOLA_NAV] $msg');
    }
  }

  static bool _bolaAcordadaOEnCurso(Map<String, dynamic>? bolaDoc) {
    if (bolaDoc == null || bolaDoc.isEmpty) return false;
    final String estado =
        (bolaDoc['estado'] ?? '').toString().trim().toLowerCase();
    return estado == 'acordada' || estado == 'en_curso';
  }

  static bool _retomarViajeBolaOperativo(
    BolaModoOperativo modo,
    Map<String, dynamic>? bolaDoc,
  ) {
    return modo == BolaModoOperativo.viajeEnCursoRai ||
        modo == BolaModoOperativo.terminalBola ||
        (modo == BolaModoOperativo.bloqueado && _bolaAcordadaOEnCurso(bolaDoc));
  }

  static Future<Map<String, dynamic>?> _cargarViajeEspejo(
    Map<String, dynamic> bolaDoc,
    String bolaId,
  ) async {
    try {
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
          await FirebaseFirestore.instance
              .collection('viajes')
              .doc(viajeId)
              .get();
      if (!snap.exists) return null;
      return snap.data();
    } catch (e) {
      _log('_cargarViajeEspejo error (sigue enlazar): $e');
      return null;
    }
  }

  static Future<Map<String, dynamic>?> _cargarViajeEspejoServer({
    required String viajeId,
  }) async {
    final String vid = viajeId.trim();
    if (vid.isEmpty) return null;
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap =
          await FirebaseFirestore.instance
              .collection('viajes')
              .doc(vid)
              .get(const GetOptions(source: Source.server));
      if (!snap.exists) return null;
      return snap.data();
    } catch (_) {
      return null;
    }
  }

  /// Tap en «Bola Ahorro» / pedir bola: tablero **ahora** (stack limpio).
  /// Solo retomar viaje operativo si la bola ya está acordada o en curso.
  static Future<bool> entrarTableroPedirBola({
    required BuildContext context,
    NavigatorState? preNav,
    bool soloTaxista = false,
  }) async {
    if (!context.mounted) return false;
    if (!soloTaxista) {
      if (!await ClienteViajeActivoGate.intentarEntrarTableroBola(context)) {
        return false;
      }
    }
    if (!context.mounted) return false;
    NavigatorState? nav = preNav ?? NavigationService.navigatorKey.currentState;
    if ((nav == null || !nav.mounted) && context.mounted) {
      nav = Navigator.of(context, rootNavigator: true);
    }
    if (nav == null || !nav.mounted) return false;

    BolaNavCoordinationGuard.markEntradaManualTablero();
    ActiveTripService.cancelarMantenimientoOverlayViaje(forzar: true);
    await NavigationService.clearAndGoBolaTablero(preNav: nav);
    ActiveTripService.notificarRebuildShell();
    _log('entrarTableroPedirBola → tablero');
    return true;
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

    try {
      await _navegarPorBolaIdImpl(
        bolaId: bid,
        preNav: preNav,
        context: context,
        desdeAccionUsuario: desdeAccionUsuario,
        bolaDocHint: bolaDocHint,
        viajeDocHint: viajeDocHint,
      );
    } catch (e) {
      _log('navegarPorBolaId error bola=$bid: $e');
      if (!desdeAccionUsuario) return;
      await _retomarViajeBolaTrasErrorNavegacion(
        bolaId: bid,
        preNav: preNav,
        context: context,
      );
    }
  }

  static Future<void> _retomarViajeBolaTrasErrorNavegacion({
    required String bolaId,
    NavigatorState? preNav,
    BuildContext? context,
  }) async {
    NavigatorState? nav = preNav ?? NavigationService.navigatorKey.currentState;
    if ((nav == null || !nav.mounted) &&
        context != null &&
        context.mounted) {
      nav = Navigator.of(context, rootNavigator: true);
    }
    if (nav == null || !nav.mounted) return;
    final String uid = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    bool esTaxista = false;
    try {
      final DocumentSnapshot<Map<String, dynamic>> bolaSnap =
          await FirebaseFirestore.instance
              .collection('bolas_pueblo')
              .doc(bolaId)
              .get(const GetOptions(source: Source.server));
      final Map<String, dynamic> bd = bolaSnap.data() ?? <String, dynamic>{};
      final String uidTx =
          (bd['uidTaxista'] ?? bd['taxistaId'] ?? '').toString().trim();
      esTaxista = uid.isNotEmpty && uid == uidTx;
    } catch (_) {}
    await _irViajeEnCursoRai(
      bolaId: bolaId,
      esTaxista: esTaxista,
      nav: nav,
      desdeAccionUsuario: true,
    );
  }

  static Future<void> _navegarPorBolaIdImpl({
    required String bolaId,
    NavigatorState? preNav,
    BuildContext? context,
    required bool desdeAccionUsuario,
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
    if (desdeAccionUsuario) {
      String refreshId = (bolaDoc['viajeEspejoId'] ?? '').toString().trim();
      if (refreshId.isEmpty) {
        final QuerySnapshot<Map<String, dynamic>> q =
            await FirebaseFirestore.instance
                .collection('viajes')
                .where('bolaPuebloId', isEqualTo: bid)
                .limit(1)
                .get(const GetOptions(source: Source.server));
        if (q.docs.isNotEmpty) {
          refreshId = q.docs.first.id;
        }
      }
      if (refreshId.isNotEmpty) {
        final Map<String, dynamic>? server =
            await _cargarViajeEspejoServer(viajeId: refreshId);
        if (server != null && server.isNotEmpty) {
          viajeDoc = server;
        }
      }
    }

    final String uid = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    final String uidTx = (bolaDoc['uidTaxista'] ?? bolaDoc['taxistaId'] ?? '')
        .toString()
        .trim();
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
      bolaDoc: bolaDoc,
    );
  }

  static Future<void> navegar({
    required BolaModoOperativo modo,
    required String bolaId,
    required bool esTaxista,
    NavigatorState? preNav,
    BuildContext? context,
    bool desdeAccionUsuario = false,
    Map<String, dynamic>? bolaDoc,
  }) async {
    NavigatorState? nav = preNav ?? NavigationService.navigatorKey.currentState;
    if ((nav == null || !nav.mounted) &&
        context != null &&
        context.mounted) {
      nav = Navigator.of(context, rootNavigator: true);
    }
    if (nav == null || !nav.mounted) return;

    if (desdeAccionUsuario) {
      await BolaPuebloRepo.reconciliarSesionBolaAtascada();
      if (!esTaxista && !_retomarViajeBolaOperativo(modo, bolaDoc)) {
        final String? uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null && uid.trim().isNotEmpty) {
          await ActiveTripService.reconciliarSesionClienteAntesDeNuevoPedido(
            uid.trim(),
          );
        }
      }
    } else if (modo == BolaModoOperativo.viajeEnCursoRai) {
      await BolaPuebloRepo.reconciliarSesionBolaAtascada();
    }

    switch (modo) {
      case BolaModoOperativo.tableroNegociacion:
        if (desdeAccionUsuario && _bolaAcordadaOEnCurso(bolaDoc)) {
          await _irViajeEnCursoRai(
            bolaId: bolaId,
            esTaxista: esTaxista,
            nav: nav,
            desdeAccionUsuario: true,
          );
          return;
        }
        if (desdeAccionUsuario) {
          BolaNavCoordinationGuard.markEntradaManualTablero();
        }
        if (NavigationService.raizEnRutaBolaTablero(nav)) {
          ActiveTripService.notificarRebuildShell();
          return;
        }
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
        final String estadoBola =
            (bolaDoc?['estado'] ?? '').toString().trim().toLowerCase();
        final bool trasAcuerdo =
            estadoBola == 'acordada' || estadoBola == 'en_curso';
        if (desdeAccionUsuario && trasAcuerdo) {
          await _irViajeEnCursoRai(
            bolaId: bolaId,
            esTaxista: esTaxista,
            nav: nav,
            desdeAccionUsuario: true,
          );
          return;
        }
        if (!desdeAccionUsuario &&
            context != null &&
            context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'El viaje Bola aún no está listo. Negociá en el tablero o '
                'reintentá en unos segundos.',
              ),
            ),
          );
        }
        if (!NavigationService.raizEnRutaBolaTablero(nav)) {
          await NavigationService.clearAndGoBolaTablero(preNav: nav);
        }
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

  static Future<void> _sembrarClienteViajeBolaEspejo({
    required String bolaId,
    required String viajeEspejoId,
    required String uidCli,
  }) async {
    final String vid = viajeEspejoId.trim();
    if (vid.isEmpty) return;

    Map<String, dynamic>? viajeDoc;
    Map<String, dynamic>? bolaDoc;
    try {
      final DocumentSnapshot<Map<String, dynamic>> vSnap =
          await FirebaseFirestore.instance
              .collection('viajes')
              .doc(vid)
              .get(const GetOptions(source: Source.server));
      if (vSnap.exists) viajeDoc = vSnap.data();
    } catch (_) {}

    try {
      final DocumentSnapshot<Map<String, dynamic>> bolaSnap =
          await FirebaseFirestore.instance
              .collection('bolas_pueblo')
              .doc(bolaId.trim())
              .get(const GetOptions(source: Source.server));
      if (bolaSnap.exists) bolaDoc = bolaSnap.data();
    } catch (_) {}

    viajeDoc ??= <String, dynamic>{};
    if (viajeDoc.isEmpty && bolaDoc != null) {
      final String uidTx = (bolaDoc['uidTaxista'] ?? '').toString().trim();
      viajeDoc = <String, dynamic>{
        'tipoServicio': 'bola_ahorro',
        'bolaPuebloId': bolaId.trim(),
        'uidCliente': uidCli,
        'clienteId': uidCli,
        'uidTaxista': uidTx,
        'taxistaId': uidTx,
        'activo': true,
        'aceptado': true,
        'estado': EstadosViaje.aceptado,
        'bolaNegociacionAbierta': false,
      };
    } else {
      viajeDoc['activo'] = true;
      viajeDoc['bolaNegociacionAbierta'] = false;
      if (viajeDoc['aceptado'] != true) {
        viajeDoc['aceptado'] = true;
      }
      final String st =
          EstadosViaje.normalizar((viajeDoc['estado'] ?? '').toString());
      if (st.isEmpty || st == EstadosViaje.pendiente || st == 'buscando') {
        viajeDoc['estado'] = EstadosViaje.aceptado;
      }
    }

    ActiveTripService.sembrarBootstrapViajeCliente(vid, viajeDoc);
    ClienteEntradaViajeCursoCoordinator.sembrarTrasCrearViaje(
      vid,
      docHint: viajeDoc,
    );
    if (!BolaModoOperativoPolicy.espejoListo(viajeDoc)) {
      _log('_sembrarClienteViajeBolaEspejo espejo parcial id=$vid (sigue overlay)');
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
      _log('_irViajeEnCursoRai: sin espejo bola=$bolaId → BolaPuebloViajeActivoPage');
      await NavigationService.cerrarTableroBolaParaViajeOperativo(
        nav: nav,
        esTaxista: esTaxista,
      );
      await NavigationService.clearAndGoPage(
        preNav: nav,
        page: BolaPuebloViajeActivoPage(bolaId: bolaId),
      );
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

    await NavigationService.cerrarTableroBolaParaViajeOperativo(
      nav: nav,
      esTaxista: esTaxista,
    );

    if (esTaxista) {
      final String vid = viajeId.trim();
      final String uid =
          (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
      ActiveTripService.registrarViajeOperativoTaxista(vid);
      ActiveTripService.bloquearShellTaxistaTrasAceptar(
        const Duration(minutes: 3),
        viajeId: vid,
      );
      ActiveTripService.mantenerOverlayViajeEnShell(const Duration(minutes: 30));
      if (uid.isNotEmpty) {
        unawaited(RaiLocalReadCache.rememberActiveTripId(uid, vid));
      }
      ShellTabController.taxistaIrARecibir();

      Map<String, dynamic>? vd;
      if (vid.isNotEmpty) {
        vd = await ViajesRepo.refrescarDocViajeEspejoBola(viajeId: vid);
        vd ??= await _cargarViajeEspejoServer(viajeId: vid);
      }

      if (uid.isNotEmpty && vid.isNotEmpty) {
        await NavigationService.esperarViajeAsignadoAlTaxista(
          viajeId: vid,
          uidTaxista: uid,
          timeout: const Duration(seconds: 12),
        );
      }

      final bool listoViajeEnCursoRai = vd != null &&
          vd.isNotEmpty &&
          uid.isNotEmpty &&
          !ViajePoolTaxistaGate.debeUsarFlujoBolaPuebloEnLugarDeViajeEnCurso(
            vd,
          ) &&
          ViajesRepo.viajeVisibleEnCursoTaxista(vd, uid);

      if (!listoViajeEnCursoRai) {
        _log(
          '_irViajeEnCursoRai taxista → BolaPuebloViajeActivoPage '
          '(espejo/sync recogida)',
        );
        await NavigationService.clearAndGoPage(
          preNav: nav,
          page: BolaPuebloViajeActivoPage(bolaId: bolaId),
        );
        ActiveTripService.notificarRebuildShell();
        return;
      }

      if (uid.isNotEmpty) {
        await NavigationService.irAViajeEnCursoTaxistaTrasAceptar(
          viajeId: vid,
          uidTaxista: uid,
          preNav: NavigationService.navigatorKey.currentState ?? nav,
        );
        await NavigationService.esperarViajeVisibleTaxistaEnCurso(
          viajeId: vid,
          uidTaxista: uid,
          timeout: const Duration(seconds: 8),
        );
      } else {
        await NavigationService.clearAndGoViajeEnCursoTaxista(preNav: nav);
      }
      ActiveTripService.bloquearShellTaxistaTrasAceptar(
        const Duration(minutes: 3),
        viajeId: vid,
      );
      ActiveTripService.notificarRebuildShell();
      return;
    }

    final String uidCli = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    if (uidCli.isNotEmpty) {
      unawaited(
        ActiveTripService.hidratarViajeActivoCliente(uidCli),
      );
      await NavigationService.esperarViajeEspejoBolaCliente(
        viajeId: viajeId,
        uidCliente: uidCli,
        timeout: const Duration(seconds: 12),
      );
    }
    final String viajeEspejoId = viajeId.trim();
    if (viajeEspejoId.isNotEmpty && uidCli.isNotEmpty) {
      await _sembrarClienteViajeBolaEspejo(
        bolaId: bolaId,
        viajeEspejoId: viajeEspejoId,
        uidCli: uidCli,
      );
    }
    ActiveTripService.mantenerOverlayViajeEnShell(const Duration(minutes: 30));

    if (ActiveTripService.viajeOperativoClienteConocido.trim().isEmpty) {
      _log('_irViajeEnCursoRai → BolaPuebloViajeActivoPage (sin sembrar espejo)');
      await NavigationService.clearAndGoPage(
        preNav: nav,
        page: BolaPuebloViajeActivoPage(bolaId: bolaId),
      );
      ActiveTripService.notificarRebuildShell();
      return;
    }

    if (NavigationService.raizEnRutaBolaTablero(nav)) {
      await NavigationService.mostrarViajeEnCursoEnShellExistente(preNav: nav);
      return;
    }

    ClienteShellNavBridge.mostrarViajeEnCursoEnShell();
    await NavigationService.clearAndGoViajeEnCursoCliente(
      preNav: nav,
      forzarReabrir: true,
    );
    ActiveTripService.notificarRebuildShell();
  }
}