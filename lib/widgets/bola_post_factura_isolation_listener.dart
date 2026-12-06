// Con [BolaAhorroPoolIsolation.activo]: factura al cerrar Bola (incluye viaje espejo).
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'package:flygo_nuevo/pantallas/comun/factura_bola_pueblo.dart';
import 'package:flygo_nuevo/servicios/bola_post_factura_cierre_sync.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/utils/bola_ahorro_pool_isolation.dart';
import 'package:flygo_nuevo/widgets/bola_post_factura_reopen_guard.dart';

class BolaPostFacturaIsolationListener extends StatefulWidget {
  const BolaPostFacturaIsolationListener({super.key, required this.child});

  final Widget child;

  @override
  State<BolaPostFacturaIsolationListener> createState() =>
      _BolaPostFacturaIsolationListenerState();
}

class _BolaPostFacturaIsolationListenerState
    extends State<BolaPostFacturaIsolationListener> {
  final List<StreamSubscription<QuerySnapshot<Map<String, dynamic>>>> _subs =
      <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
  final Set<String> _primeraEmisionKeys = <String>{};
  String? _ultimaBolaOfrecida;
  bool _facturaEnCurso = false;

  @override
  void initState() {
    super.initState();
    unawaited(_arrancar());
  }

  Future<void> _arrancar() async {
    if (!BolaAhorroPoolIsolation.activo) return;
    await BolaPostFacturaReopenGuard.hydrateFromPrefs();
    final User? u = FirebaseAuth.instance.currentUser;
    if (u == null || !mounted) return;
    final String uid = u.uid.trim();

    void listenQuery(Query<Map<String, dynamic>> q, String roleKey) {
      _subs.add(
        q.snapshots().listen(
          (QuerySnapshot<Map<String, dynamic>> snap) {
            unawaited(_onSnap(snap, uid, roleKey: roleKey));
          },
          onError: (_) {},
        ),
      );
    }

    listenQuery(
      FirebaseFirestore.instance
          .collection('bolas_pueblo')
          .where('uidCliente', isEqualTo: uid)
          .where('estado', isEqualTo: 'finalizada')
          .orderBy('finalizadaEn', descending: true)
          .limit(1),
      'cli_uidCliente',
    );
    listenQuery(
      FirebaseFirestore.instance
          .collection('bolas_pueblo')
          .where('uidTaxista', isEqualTo: uid)
          .where('estado', isEqualTo: 'finalizada')
          .orderBy('finalizadaEn', descending: true)
          .limit(1),
      'tx',
    );
    listenQuery(
      FirebaseFirestore.instance
          .collection('bolas_pueblo')
          .where('createdByUid', isEqualTo: uid)
          .where('estado', isEqualTo: 'finalizada')
          .orderBy('finalizadaEn', descending: true)
          .limit(1),
      'cli_owner',
    );
  }

  bool _participaBolaFinalizada(Map<String, dynamic> d, String uid) {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    final String uidTx = (d['uidTaxista'] ?? '').toString().trim();
    final String uidCli = (d['uidCliente'] ?? '').toString().trim();
    final String owner = (d['createdByUid'] ?? '').toString().trim();
    if (uidTx == u || uidCli == u) return true;
    if (owner == u && (d['tipo'] ?? '').toString().trim() == 'pedido') {
      return true;
    }
    return false;
  }

  String _roleDesdeBola(Map<String, dynamic> d, String uid) {
    final String uidTx = (d['uidTaxista'] ?? '').toString().trim();
    if (uid.trim() == uidTx) return 'taxista';
    return 'cliente';
  }

  bool _finalizacionReciente(Map<String, dynamic> d, {int segundos = 120}) {
    final dynamic fin = d['finalizadaEn'];
    DateTime? dt;
    if (fin is Timestamp) dt = fin.toDate();
    if (fin is DateTime) dt = fin;
    if (dt == null) return true;
    return DateTime.now().difference(dt).inSeconds <= segundos;
  }

  Future<void> _onSnap(
    QuerySnapshot<Map<String, dynamic>> snap,
    String uid, {
    required String roleKey,
  }) async {
    if (!mounted) return;
    final bool primera = !_primeraEmisionKeys.contains(roleKey);
    if (primera) {
      _primeraEmisionKeys.add(roleKey);
      if (snap.docs.isNotEmpty) {
        final doc = snap.docs.first;
        final d = doc.data();
        if (_finalizacionReciente(d)) {
          await _ofrecer(doc.id, d, uid);
        }
      }
      return;
    }
    for (final DocumentChange<Map<String, dynamic>> change in snap.docChanges) {
      if (change.type != DocumentChangeType.added &&
          change.type != DocumentChangeType.modified) {
        continue;
      }
      final Map<String, dynamic>? raw = change.doc.data();
      if (raw == null) continue;
      if ((raw['estado'] ?? '').toString().trim() != 'finalizada') continue;
      await _ofrecer(change.doc.id, raw, uid);
    }
  }

  Future<void> _ofrecer(
    String bolaId,
    Map<String, dynamic> d,
    String uid,
  ) async {
    if (!_participaBolaFinalizada(d, uid)) return;
    final String role = _roleDesdeBola(d, uid);
    if (await BolaPostFacturaReopenGuard.shouldSuppressAsync(
      bolaId,
      role: role,
      bolaData: d,
    )) {
      return;
    }
    if (!mounted) return;
    if (_ultimaBolaOfrecida == bolaId || _facturaEnCurso) return;
    _facturaEnCurso = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      unawaited(_abrirFactura(bolaId, role, bolaData: d));
    });
  }

  Future<void> _abrirFactura(
    String bolaId,
    String role, {
    Map<String, dynamic>? bolaData,
  }) async {
    bool mostrada = false;
    try {
      if (!mounted) return;
      if (bolaData != null) {
        await BolaPostFacturaCierreSync.esperarCierreViajeEspejo(
          bolaData: bolaData,
        );
      }
      if (!mounted) return;
      if (await BolaPostFacturaReopenGuard.shouldSuppressAsync(
        bolaId,
        role: role,
        bolaData: bolaData,
      )) {
        return;
      }
      final NavigatorState? nav = NavigationService.navigatorKey.currentState;
      if (nav == null || !nav.mounted) return;

      _ultimaBolaOfrecida = bolaId;
      BolaPostFacturaReopenGuard.markOpened(bolaId, role: role);

      await FacturaBolaPueblo.mostrar(
        nav.context,
        bolaId: bolaId,
        role: role,
      );
      await BolaPostFacturaReopenGuard.markCompleted(
        bolaId: bolaId,
        role: role,
        uid: FirebaseAuth.instance.currentUser?.uid,
      );
      mostrada = true;
    } finally {
      if (mounted) {
        _facturaEnCurso = false;
        if (!mostrada) _ultimaBolaOfrecida = null;
      }
    }
  }

  @override
  void dispose() {
    for (final StreamSubscription<QuerySnapshot<Map<String, dynamic>>> s
        in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}