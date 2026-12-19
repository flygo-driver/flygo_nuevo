// lib/widgets/bola_post_factura_listener.dart
//
// Si una Bola Ahorro pura (sin viaje espejo) pasa a `finalizada` mientras la
// contraparte no está en el diálogo de confirmación, abre [FacturaBolaPueblo]
// de inmediato (sin espera artificial).
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'package:flygo_nuevo/pantallas/comun/factura_bola_pueblo.dart';
import 'package:flygo_nuevo/servicios/bola_post_factura_cierre_sync.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/widgets/bola_post_factura_reopen_guard.dart';
import 'package:flygo_nuevo/utils/bola_ahorro_pool_isolation.dart';

class BolaPostFacturaListener extends StatefulWidget {
  final Widget child;

  const BolaPostFacturaListener({super.key, required this.child});

  @override
  State<BolaPostFacturaListener> createState() =>
      _BolaPostFacturaListenerState();
}

class _BolaPostFacturaListenerState extends State<BolaPostFacturaListener> {
  final List<StreamSubscription<QuerySnapshot<Map<String, dynamic>>>> _subs =
      <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
  bool _primeraEmisionCliente = true;
  bool _primeraEmisionTaxista = true;
  String? _ultimaBolaOfrecida;
  bool _facturaEnCurso = false;

  @override
  void initState() {
    super.initState();
    unawaited(_arrancar());
  }

  Future<void> _arrancar() async {
    if (BolaAhorroPoolIsolation.bloquearInterferenciaEnFlujoPool()) return;
    await BolaPostFacturaReopenGuard.hydrateFromPrefs();
    final User? u = FirebaseAuth.instance.currentUser;
    if (u == null || !mounted) return;

    final Query<Map<String, dynamic>> qCliente = FirebaseFirestore.instance
        .collection('bolas_pueblo')
        .where('uidCliente', isEqualTo: u.uid)
        .where('estado', isEqualTo: 'finalizada')
        .orderBy('finalizadaEn', descending: true)
        .limit(1);

    final Query<Map<String, dynamic>> qTaxista = FirebaseFirestore.instance
        .collection('bolas_pueblo')
        .where('uidTaxista', isEqualTo: u.uid)
        .where('estado', isEqualTo: 'finalizada')
        .orderBy('finalizadaEn', descending: true)
        .limit(1);

    final Query<Map<String, dynamic>> qOwner = FirebaseFirestore.instance
        .collection('bolas_pueblo')
        .where('createdByUid', isEqualTo: u.uid)
        .where('estado', isEqualTo: 'finalizada')
        .orderBy('finalizadaEn', descending: true)
        .limit(1);

    void listen(
      Query<Map<String, dynamic>> q, {
      required bool comoClienteHint,
    }) {
      _subs.add(
        q.snapshots().listen(
          (QuerySnapshot<Map<String, dynamic>> snap) {
            unawaited(_onBolasSnap(snap, u.uid, comoClienteHint: comoClienteHint));
          },
          onError: (_) {},
        ),
      );
    }

    listen(qCliente, comoClienteHint: true);
    listen(qTaxista, comoClienteHint: false);
    listen(qOwner, comoClienteHint: true);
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

  bool _debeOfrecerFacturaBola(Map<String, dynamic> d) {
    return (d['estado'] ?? '').toString().trim().toLowerCase() == 'finalizada';
  }

  String _roleDesdeBola(Map<String, dynamic> d, String uid) {
    final String uidTx = (d['uidTaxista'] ?? '').toString().trim();
    return uid.trim() == uidTx ? 'taxista' : 'cliente';
  }

  /// Solo al abrir la app: recupera factura si acaba de cerrarse hace segundos
  /// y el usuario aún no la vio (p. ej. reinició la app al instante).
  bool _finalizacionHaceSegundos(Map<String, dynamic> d, {int segundos = 90}) {
    final dynamic fin = d['finalizadaEn'];
    DateTime? dt;
    if (fin is Timestamp) dt = fin.toDate();
    if (fin is DateTime) dt = fin;
    if (dt == null) return false;
    return DateTime.now().difference(dt).inSeconds <= segundos;
  }

  Future<void> _onBolasSnap(
    QuerySnapshot<Map<String, dynamic>> snap,
    String uid, {
    required bool comoClienteHint,
  }) async {
    if (!mounted) return;

    final bool primera =
        comoClienteHint ? _primeraEmisionCliente : _primeraEmisionTaxista;
    if (primera) {
      if (comoClienteHint) {
        _primeraEmisionCliente = false;
      } else {
        _primeraEmisionTaxista = false;
      }
      if (snap.docs.isNotEmpty) {
        final QueryDocumentSnapshot<Map<String, dynamic>> doc = snap.docs.first;
        final Map<String, dynamic> d = doc.data();
        if (_debeOfrecerFacturaBola(d) &&
            _participaBolaFinalizada(d, uid) &&
            _finalizacionHaceSegundos(d)) {
          await _ofrecerFacturaSiCorresponde(doc.id, d, uid);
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
      final Map<String, dynamic> d = raw;
      if (!_debeOfrecerFacturaBola(d)) continue;
      if (!_participaBolaFinalizada(d, uid)) continue;
      await _ofrecerFacturaSiCorresponde(change.doc.id, d, uid);
    }
  }

  Future<void> _ofrecerFacturaSiCorresponde(
    String bolaId,
    Map<String, dynamic> d,
    String uid,
  ) async {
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
      unawaited(_abrirFactura(bolaId, role, bolaData: d, uid: uid));
    });
  }

  Future<void> _abrirFactura(
    String bolaId,
    String role, {
    Map<String, dynamic>? bolaData,
    String? uid,
  }) async {
    bool mostrada = false;
    try {
      if (!mounted) return;
      if (await BolaPostFacturaReopenGuard.shouldSuppressAsync(
        bolaId,
        role: role,
        bolaData: bolaData,
      )) {
        return;
      }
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
      final String? uid = FirebaseAuth.instance.currentUser?.uid;
      await BolaPostFacturaReopenGuard.markCompleted(
        bolaId: bolaId,
        role: role,
        uid: uid,
      );
      if (role == 'taxista' && nav.mounted) {
        final String vid = bolaData != null
            ? BolaPostFacturaCierreSync.viajeEspejoDesdeBola(bolaData)
            : '';
        await NavigationService.irAlInicioTaxista(
          context: nav.context,
          viajeIdCompletado: vid.isNotEmpty ? vid : null,
        );
      }
      mostrada = true;
    } catch (_) {
    } finally {
      if (mounted) {
        _facturaEnCurso = false;
        if (!mostrada) {
          _ultimaBolaOfrecida = null;
        }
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
