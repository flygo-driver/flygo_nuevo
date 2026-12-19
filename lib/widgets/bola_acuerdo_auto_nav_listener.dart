// Tras pasar de abierta → acordada/en_curso, abre Mi viaje Bola (shell aislado del pool).
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/app_flavor.dart';
import 'package:flygo_nuevo/servicios/bola_entrada_viaje_coordinator.dart';
import 'package:flygo_nuevo/servicios/bola_nav_coordination_guard.dart';
import 'package:flygo_nuevo/servicios/bola_pueblo_repo.dart';
import 'package:flygo_nuevo/utils/bola_ahorro_pool_isolation.dart';

class BolaAcuerdoAutoNavListener extends StatefulWidget {
  const BolaAcuerdoAutoNavListener({super.key, required this.child});

  final Widget child;

  @override
  State<BolaAcuerdoAutoNavListener> createState() =>
      _BolaAcuerdoAutoNavListenerState();
}

class _BolaAcuerdoAutoNavListenerState
    extends State<BolaAcuerdoAutoNavListener> {
  StreamSubscription<Map<String, String>?>? _sub;
  String? _prevBolaId;
  String? _prevEstado;
  bool _navEnCurso = false;

  @override
  void initState() {
    super.initState();
    if (!BolaAhorroPoolIsolation.activo) return;

    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty) return;

    if (isPasajeroCapableFlavor) {
      _sub = BolaPuebloRepo.streamBolaActivaCliente(uid.trim()).listen(
        (Map<String, String>? a) => _onBolaActiva(a, uid.trim()),
        onError: (_) {},
      );
    } else if (isConductorFlavor) {
      _sub = BolaPuebloRepo.streamBolaActivaTaxista(uid.trim()).listen(
        (Map<String, String>? a) => _onBolaActiva(a, uid.trim()),
        onError: (_) {},
      );
    }
  }

  void _onBolaActiva(Map<String, String>? activa, String uid) {
    if (!mounted) return;

    if (activa == null) {
      _prevBolaId = null;
      _prevEstado = null;
      return;
    }

    final String id = (activa['id'] ?? '').trim();
    final String estado = (activa['estado'] ?? '').trim();
    if (id.isEmpty) return;

    final bool acabaDeEntrarOperativo = _prevBolaId == id &&
        _prevEstado != null &&
        _prevEstado != 'acordada' &&
        _prevEstado != 'en_curso' &&
        (estado == 'acordada' || estado == 'en_curso');

    _prevBolaId = id;
    _prevEstado = estado;

    if (!acabaDeEntrarOperativo || _navEnCurso) return;
    if (BolaNavCoordinationGuard.entradaManualTableroReciente) return;

    _navEnCurso = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _navEnCurso = false;
        return;
      }
      unawaited(() async {
        try {
          if (uid.isEmpty) return;
          final DocumentSnapshot<Map<String, dynamic>> bolaSnap =
              await FirebaseFirestore.instance
                  .collection('bolas_pueblo')
                  .doc(id)
                  .get();
          final Map<String, dynamic> bd =
              bolaSnap.data() ?? <String, dynamic>{};
          await BolaEntradaViajeCoordinator.navegarPorBolaId(
            bolaId: id,
            context: context,
            desdeAccionUsuario: true,
            bolaDocHint: bd,
          );
        } finally {
          if (mounted) _navEnCurso = false;
        }
      }());
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}