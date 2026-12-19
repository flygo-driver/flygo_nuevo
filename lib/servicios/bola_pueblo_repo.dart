import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flygo_nuevo/config/plataforma_economia.dart';
import 'package:flygo_nuevo/servicios/bola_pueblo_firestore_sync.dart';
import 'package:flygo_nuevo/servicios/tarifa_service_unificado.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';
import 'package:flygo_nuevo/modelo/tarifas_tramos_config.dart';
import 'package:flygo_nuevo/utils/bola_ahorro_pool_isolation.dart';
import 'package:flygo_nuevo/utils/vehiculo_solicitado_pool.dart';

class BolaAceptarAcuerdoResult {
  const BolaAceptarAcuerdoResult({
    required this.idempotent,
    required this.espejoSincronizado,
  });

  final bool idempotent;
  final bool espejoSincronizado;
}

class BolaPuebloRepo {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('bolas_pueblo');
  /// Tras acordar la bola puede pasar mucho tiempo hasta pickup + PIN; 20 min era demasiado corto.
  static const Duration vigenciaCodigoInicio = Duration(hours: 24);
  static const double baseBolaFactor = 0.50; // 50% de tarifa normal estimada.
  static const double ofertaMinFactorSobreBase = 0.80; // 80% de la base bola.
  static const double ofertaMaxFactorSobreNormal =
      1.10; // hasta 110% de tarifa normal.

  /// Contraoferta: por encima del [ofertaMaxRd] sugerido hasta este factor (25%).
  static const double contraofertaFlexibleFactorSobreMax = 1.25;

  static double topeContraofertaFlexible(double maxRd) {
    if (!maxRd.isFinite || maxRd <= 0) return maxRd;
    return double.parse(
      (maxRd * contraofertaFlexibleFactorSobreMax).toStringAsFixed(2),
    );
  }

  /// Monto por encima del máximo sugerido del tablero pero aún permitido como contraoferta.
  static bool contraofertaSuperaTopeSugerido(double montoRd, double maxRd) {
    if (maxRd <= 0 || !montoRd.isFinite) return false;
    return montoRd > maxRd + 1e-6;
  }

  /// null = válido. Contraofertas admiten hasta [topeContraofertaFlexible].
  static String? validarMontoContraofertaBola(
    double montoRd, {
    required double minRd,
    required double maxRd,
  }) {
    if (montoRd <= 0 || !montoRd.isFinite) {
      return 'Indicá un monto válido.';
    }
    if (minRd > 0 && montoRd < minRd - 1e-6) {
      return 'Está por debajo del mínimo (RD\$${minRd.toStringAsFixed(0)}).';
    }
    final flex = topeContraofertaFlexible(maxRd);
    if (flex > 0 && montoRd > flex + 1e-6) {
      return 'Supera el tope máximo de contraoferta '
          '(RD\$${flex.toStringAsFixed(0)}).';
    }
    return null;
  }

  /// null = válido. Mensaje corto para UI cuando el monto sale del rango bola.
  static String? validarMontoEnRangoBola(
    double montoRd, {
    required double minRd,
    required double maxRd,
  }) {
    if (minRd <= 0 || maxRd <= 0 || !montoRd.isFinite) return null;
    if (montoRd < minRd) return 'Está por debajo del promedio establecido.';
    if (montoRd > maxRd) return 'Está por encima del promedio establecido.';
    return null;
  }

  static const List<String> tipos = <String>['pedido', 'oferta'];
  static const List<String> estadosPublicacion = <String>[
    'abierta',
    'acordada',
    'en_curso',
    'finalizada',
    'cancelada',
  ];
  static const List<String> estadosOferta = <String>[
    'pendiente',
    'aceptada',
    'rechazada',
    'retirada',
  ];
  static const List<String> metodosPagoBola = <String>[
    'efectivo',
    'transferencia',
    'tarjeta',
  ];

  static Stream<QuerySnapshot<Map<String, dynamic>>> streamTablero() {
    return _col.orderBy('createdAt', descending: true).limit(200).snapshots();
  }

  static String? _normalizarTipoVehiculoPreferidoBola(String? raw) {
    final t = (raw ?? '').trim();
    if (t.isEmpty ||
        t.toLowerCase() == 'cualquiera' ||
        t.toLowerCase() == 'cualquier') {
      return null;
    }
    final n = TarifasTramosConfig.normalizarClaveVehiculo(t);
    if (n.isEmpty) return null;
    return n;
  }

  /// Bolas cuyo espejo en `viajes` fue borrado en consola y no se pudo cerrar en Firestore.
  static final Set<String> _bolasOcultasEspejoMuerto = <String>{};

  /// Pasajero efectivo en bola (`uidCliente` o autor de un pedido).
  static String uidClienteEfectivo(Map<String, dynamic> d) {
    final String uidCli = (d['uidCliente'] ?? '').toString().trim();
    if (uidCli.isNotEmpty) return uidCli;
    final String tipo = (d['tipo'] ?? '').toString().trim().toLowerCase();
    final String owner = (d['createdByUid'] ?? '').toString().trim();
    if (tipo == 'pedido' && owner.isNotEmpty) return owner;
    return '';
  }

  /// ¿El cliente ya tiene pedido/acuerdo/viaje bola activo? (una sola a la vez).
  static bool clienteTieneBolaActivaEnDoc(Map<String, dynamic> d, String uid) {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    final String estado = (d['estado'] ?? '').toString().trim();
    if (estado != 'abierta' &&
        estado != 'acordada' &&
        estado != 'en_curso') {
      return false;
    }
    final String owner = (d['createdByUid'] ?? '').toString().trim();
    final String uidCli = (d['uidCliente'] ?? '').toString().trim();
    final String tipo = (d['tipo'] ?? '').toString().trim().toLowerCase();
    if (uidCli == u) return true;
    if (owner == u && tipo == 'pedido') return true;
    return false;
  }

  static Map<String, String>? bolaActivaClienteDesdeTablero(
    QuerySnapshot<Map<String, dynamic>> snap,
    String uid,
  ) {
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
      if (clienteTieneBolaActivaEnDoc(doc.data(), uid)) {
        return <String, String>{
          'id': doc.id,
          'estado': (doc.data()['estado'] ?? '').toString().trim(),
        };
      }
    }
    return null;
  }

  /// Taxista con acuerdo o viaje en curso (conductor asignado).
  static bool taxistaTieneBolaActivaEnDoc(Map<String, dynamic> d, String uid) {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    final String estado = (d['estado'] ?? '').toString().trim();
    if (estado != 'acordada' && estado != 'en_curso') return false;
    final String uidTx = (d['uidTaxista'] ?? '').toString().trim();
    return uidTx == u;
  }

  static Map<String, String>? bolaActivaTaxistaDesdeTablero(
    QuerySnapshot<Map<String, dynamic>> snap,
    String uid,
  ) {
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
      if (taxistaTieneBolaActivaEnDoc(doc.data(), uid)) {
        return <String, String>{
          'id': doc.id,
          'estado': (doc.data()['estado'] ?? '').toString().trim(),
        };
      }
    }
    return null;
  }

  /// Firestore: bola acordada/en_curso del pasajero (no limpiar sesión pool al retomar).
  static Future<bool> clienteTieneBolaAcordadaOEnCurso(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    try {
      final QuerySnapshot<Map<String, dynamic>> qCli = await _col
          .where('uidCliente', isEqualTo: u)
          .where('estado', whereIn: <String>['acordada', 'en_curso'])
          .limit(1)
          .get();
      if (qCli.docs.isNotEmpty) return true;
      final QuerySnapshot<Map<String, dynamic>> qPed = await _col
          .where('createdByUid', isEqualTo: u)
          .where('tipo', isEqualTo: 'pedido')
          .where('estado', whereIn: <String>['acordada', 'en_curso'])
          .limit(1)
          .get();
      return qPed.docs.isNotEmpty;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[BOLA_NAV] clienteTieneBolaAcordadaOEnCurso: $e');
      }
      return false;
    }
  }

  static Stream<Map<String, String>?> streamBolaActivaCliente(String uid) {
    final String u = uid.trim();
    if (u.isEmpty) return Stream<Map<String, String>?>.value(null);
    return streamTablero().map((snap) => bolaActivaClienteDesdeTablero(snap, u));
  }

  static Stream<Map<String, String>?> streamBolaActivaTaxista(String uid) {
    final String u = uid.trim();
    if (u.isEmpty) return Stream<Map<String, String>?>.value(null);
    return streamTablero().map((snap) => bolaActivaTaxistaDesdeTablero(snap, u));
  }

  /// Impide un segundo pedido mientras haya bola abierta/acordada/en curso.
  static Future<void> assertClientePuedePedirNuevaBola(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) throw Exception('Sesión inválida');

    final QuerySnapshot<Map<String, dynamic>> qs = await _col
        .orderBy('createdAt', descending: true)
        .limit(200)
        .get();
    if (bolaActivaClienteDesdeTablero(qs, u) != null) {
      throw Exception(
        'Ya tenés una bola activa. Seguí ese viaje o cancelala antes de pedir otra.',
      );
    }

    final QuerySnapshot<Map<String, dynamic>> qCli = await _col
        .where('uidCliente', isEqualTo: u)
        .where('estado', whereIn: <String>['acordada', 'en_curso'])
        .limit(1)
        .get();
    if (qCli.docs.isNotEmpty) {
      throw Exception(
        'Ya tenés un acuerdo Bola en curso. Finalizalo antes de pedir otra.',
      );
    }
  }

  /// ¿Mostrar esta publicación en el tablero? (oculta canceladas/finalizadas).
  static bool visibleEnTablero(
    Map<String, dynamic> m,
    String uid, {
    String? bolaId,
  }) {
    if (bolaId != null && _bolasOcultasEspejoMuerto.contains(bolaId)) {
      return false;
    }
    final String estado = (m['estado'] ?? '').toString().trim();
    if (estado == 'cancelada' || estado == 'finalizada') return false;
    final String ownerUid = (m['createdByUid'] ?? '').toString();
    final String uidTx = (m['uidTaxista'] ?? '').toString();
    final String uidCli = (m['uidCliente'] ?? '').toString();
    if (estado == 'abierta' || estado == 'en_curso') return true;
    if (estado == 'acordada') {
      return ownerUid == uid || uidTx == uid || uidCli == uid;
    }
    return false;
  }

  static Future<bool> bolaSigueOperativa(String bolaId) async {
    final String bid = bolaId.trim();
    if (bid.isEmpty) return false;
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap = await _col.doc(bid).get();
      if (!snap.exists) return false;
      final String e = (snap.data()?['estado'] ?? '').toString().trim();
      return e != 'cancelada' && e != 'finalizada';
    } catch (_) {
      return true;
    }
  }

  static bool _espejoViajeInactivo(Map<String, dynamic>? vd) {
    if (vd == null) return true;
    if (vd['completado'] == true) return true;
    final String est = (vd['estado'] ?? '').toString().trim().toLowerCase();
    if (est == 'cancelado' || est == 'completado') return true;
    return vd['activo'] != true;
  }

  static Future<void> _limpiarViajeActivoIdUsuario(String uid) async {
    try {
      await _db.collection('usuarios').doc(uid).set(<String, dynamic>{
        'viajeActivoId': '',
        'updatedAt': FieldValue.serverTimestamp(),
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('[BOLA_AHORRO] limpiar viajeActivoId $uid: $e');
    }
  }

  /// Solo memoria de sesión: oculta bolas con espejo muerto sin escribir Firestore.
  static Future<Set<String>> _ocultarBolasEspejoMuertoEnSesionSinEscrituras(
    String u,
  ) async {
    final Set<String> ocultar = <String>{};
    try {
      final QuerySnapshot<Map<String, dynamic>> qs = await _col
          .orderBy('createdAt', descending: true)
          .limit(200)
          .get();
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in qs.docs) {
        final Map<String, dynamic> d = doc.data();
        final String estado = (d['estado'] ?? '').toString().trim();
        if (estado == 'cancelada' || estado == 'finalizada') continue;

        final String owner = (d['createdByUid'] ?? '').toString();
        final String uidTx = (d['uidTaxista'] ?? '').toString();
        final String uidCli = (d['uidCliente'] ?? '').toString();
        if (u != owner && u != uidTx && u != uidCli) continue;

        final String viajeEspejoId =
            (d['viajeEspejoId'] ?? '').toString().trim();
        if (viajeEspejoId.isEmpty) continue;

        try {
          final DocumentSnapshot<Map<String, dynamic>> vSnap =
              await _db.collection('viajes').doc(viajeEspejoId).get();
          if (vSnap.exists && !_espejoViajeInactivo(vSnap.data())) {
            continue;
          }
        } catch (_) {
          // Sin lectura del espejo: tratar como muerto para no ensuciar el pool.
        }
        ocultar.add(doc.id);
      }
    } catch (e, st) {
      debugPrint('[BOLA_AHORRO] ocultar espejo muerto sesión $e\n$st');
    }
    return ocultar;
  }

  /// Si borraste el doc en `viajes` (consola) pero la bola sigue en `bolas_pueblo`.
  static Future<Set<String>> _reconciliarBolasEspejoBorrado(String u) async {
    final Set<String> ocultar = <String>{};
    try {
      final QuerySnapshot<Map<String, dynamic>> qs = await _col
          .orderBy('createdAt', descending: true)
          .limit(200)
          .get();
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in qs.docs) {
        final Map<String, dynamic> d = doc.data();
        final String estado = (d['estado'] ?? '').toString().trim();
        if (estado == 'cancelada' || estado == 'finalizada') continue;

        final String owner = (d['createdByUid'] ?? '').toString();
        final String uidTx = (d['uidTaxista'] ?? '').toString();
        final String uidCli = (d['uidCliente'] ?? '').toString();
        if (u != owner && u != uidTx && u != uidCli) continue;

        final String viajeEspejoId =
            (d['viajeEspejoId'] ?? '').toString().trim();
        if (viajeEspejoId.isEmpty) continue;

        final DocumentSnapshot<Map<String, dynamic>> vSnap =
            await _db.collection('viajes').doc(viajeEspejoId).get();
        if (vSnap.exists &&
            !_espejoViajeInactivo(vSnap.data())) {
          continue;
        }

        try {
          final DocumentSnapshot<Map<String, dynamic>> userSnap =
              await _db.collection('usuarios').doc(u).get();
          final String activo =
              (userSnap.data()?['viajeActivoId'] ?? '').toString().trim();
          if (activo == viajeEspejoId) {
            await _limpiarViajeActivoIdUsuario(u);
          }
        } catch (e) {
          debugPrint('[BOLA_AHORRO] reconciliar espejo viajeActivoId: $e');
        }

        ocultar.add(doc.id);

        if (estado == 'acordada') {
          try {
            await doc.reference.set(<String, dynamic>{
              'estado': 'cancelada',
              'estadoViajeBola': 'cancelada',
              'canceladaEn': FieldValue.serverTimestamp(),
              'canceladaPor': u,
              'viajeEspejoId': '',
              'errorSyncViajeEspejo': true,
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
          } catch (e) {
            debugPrint(
              '[BOLA_AHORRO] cancelar bola acordada espejo muerto ${doc.id}: $e',
            );
            ocultar.add(doc.id);
          }
        } else if (estado == 'abierta') {
          try {
            await doc.reference.set(<String, dynamic>{
              'viajeEspejoId': '',
              'errorSyncViajeEspejo': true,
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
          } catch (e) {
            debugPrint(
              '[BOLA_AHORRO] limpiar espejo abierta ${doc.id}: $e',
            );
            ocultar.add(doc.id);
          }
        } else {
          ocultar.add(doc.id);
        }
      }
    } catch (e, st) {
      debugPrint('[BOLA_AHORRO] _reconciliarBolasEspejoBorrado $e\n$st');
    }
    return ocultar;
  }

  /// Si borraste/cancelaste en consola: limpia `viajeActivoId` y cierra bolas huérfanas.
  static Future<Set<String>> reconciliarSesionBolaAtascada({String? uid}) async {
    final String u =
        (uid ?? FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    if (u.isEmpty) return <String>{};

    if (BolaAhorroPoolIsolation.bloquearInterferenciaEnFlujoPool()) {
      final Set<String> ocultar =
          await _ocultarBolasEspejoMuertoEnSesionSinEscrituras(u);
      _bolasOcultasEspejoMuerto
        ..clear()
        ..addAll(ocultar);
      return ocultar;
    }

    try {
      final DocumentSnapshot<Map<String, dynamic>> userSnap =
          await _db.collection('usuarios').doc(u).get();
      final String vid =
          (userSnap.data()?['viajeActivoId'] ?? '').toString().trim();
      if (vid.isNotEmpty) {
        final DocumentSnapshot<Map<String, dynamic>> vSnap =
            await _db.collection('viajes').doc(vid).get();
        if (!vSnap.exists) {
          await _limpiarViajeActivoIdUsuario(u);
        } else {
          final Map<String, dynamic> vd = vSnap.data() ?? <String, dynamic>{};
          final String bolaId = (vd['bolaPuebloId'] ?? vd['bolaId'] ?? '')
              .toString()
              .trim();
          final bool esBola =
              (vd['tipoServicio'] ?? '').toString().trim() == 'bola_ahorro' ||
                  bolaId.isNotEmpty;
          if (esBola) {
            var debeLimpiar = false;
            if (bolaId.isEmpty) {
              debeLimpiar = _espejoViajeInactivo(vd);
            } else {
              debeLimpiar = !await bolaSigueOperativa(bolaId);
            }

            if (debeLimpiar) {
              await _limpiarViajeActivoIdUsuario(u);
              if (vd['activo'] == true) {
                try {
                  await _db.collection('viajes').doc(vid).set(<String, dynamic>{
                    'activo': false,
                    'updatedAt': FieldValue.serverTimestamp(),
                    'actualizadoEn': FieldValue.serverTimestamp(),
                  }, SetOptions(merge: true));
                } catch (e) {
                  debugPrint(
                    '[BOLA_AHORRO] reconciliar desactivar espejo $vid: $e',
                  );
                }
              }
            }
          }
        }
      }
    } catch (e, st) {
      debugPrint('[BOLA_AHORRO] reconciliar viajeActivoId $e\n$st');
    }

    final Set<String> ocultar = await _reconciliarBolasEspejoBorrado(u);
    _bolasOcultasEspejoMuerto
      ..clear()
      ..addAll(ocultar);
    return ocultar;
  }

  /// Vista previa de tarifas (mismo criterio que [crearPublicacion]) para el formulario.
  static ({
    double tarifaNormalRd,
    double tarifaBaseBolaRd,
    double ofertaMinRd,
    double ofertaMaxRd,
  }) previewMontosPublicacion(double distanciaKm) {
    if (distanciaKm <= 0) {
      return (
        tarifaNormalRd: 0.0,
        tarifaBaseBolaRd: 0.0,
        ofertaMinRd: 0.0,
        ofertaMaxRd: 0.0,
      );
    }
    final double tarifaNormalRd =
        TarifaServiceUnificado.precioNormalCarroReferenciaSync(distanciaKm);
    final double tarifaBaseBolaRd =
        double.parse((tarifaNormalRd * baseBolaFactor).toStringAsFixed(2));
    final double ofertaMinRd = double.parse(
        (tarifaBaseBolaRd * ofertaMinFactorSobreBase).toStringAsFixed(2));
    final double ofertaMaxRd = double.parse(
        (tarifaNormalRd * ofertaMaxFactorSobreNormal).toStringAsFixed(2));
    return (
      tarifaNormalRd: tarifaNormalRd,
      tarifaBaseBolaRd: tarifaBaseBolaRd,
      ofertaMinRd: ofertaMinRd,
      ofertaMaxRd: ofertaMaxRd,
    );
  }

  static Future<String> crearPublicacion({
    required String uid,
    required String rol,
    required String nombre,
    required String tipo,
    required String origen,
    required String destino,
    required double distanciaKm,
    required DateTime fechaSalida,
    String nota = '',
    double? origenLat,
    double? origenLon,
    double? destinoLat,
    double? destinoLon,
    int pasajeros = 1,

    /// Si viene en rango [ofertaMin,ofertaMax] se guarda como [montoSugeridoRd]; si no, usa la base bola.
    double? montoPropuestoRd,

    /// Opcional (pedido cliente): Carro, Jeepeta, etc. Si vacío, cualquier taxista bola puede ofertar.
    String? tipoVehiculoPreferido,
  }) async {
    final t = tipo.trim().toLowerCase();
    if (!tipos.contains(t)) throw Exception('Tipo inválido');
    if (origen.trim().isEmpty || destino.trim().isEmpty) {
      throw Exception('Origen y destino son obligatorios');
    }
    if (uid.trim().isEmpty) throw Exception('Sesión inválida');
    if (t == 'pedido') {
      await assertClientePuedePedirNuevaBola(uid);
    }
    if (distanciaKm <= 0) throw Exception('Distancia inválida');
    final int pax = pasajeros.clamp(1, 8);
    final double tarifaNormalRd =
        await TarifaServiceUnificado.precioNormalCarroReferencia(distanciaKm);
    final double tarifaBaseBolaRd =
        double.parse((tarifaNormalRd * baseBolaFactor).toStringAsFixed(2));
    final double ofertaMinRd = double.parse(
        (tarifaBaseBolaRd * ofertaMinFactorSobreBase).toStringAsFixed(2));
    final double ofertaMaxRd = double.parse(
        (tarifaNormalRd * ofertaMaxFactorSobreNormal).toStringAsFixed(2));

    double montoSugeridoRd = tarifaBaseBolaRd;
    if (montoPropuestoRd != null &&
        montoPropuestoRd.isFinite &&
        montoPropuestoRd > 0) {
      final x = double.parse(montoPropuestoRd.toStringAsFixed(2));
      if (x >= ofertaMinRd && x <= ofertaMaxRd) {
        montoSugeridoRd = x;
      }
    }

    final String? preferidoNorm = t == 'pedido'
        ? _normalizarTipoVehiculoPreferidoBola(tipoVehiculoPreferido)
        : null;

    final doc = <String, dynamic>{
      'createdByUid': uid.trim(),
      'createdByRol': rol.trim().toLowerCase(),
      'createdByNombre': nombre.trim().isEmpty ? 'Usuario' : nombre.trim(),
      'tipo': t,
      'origen': origen.trim(),
      'destino': destino.trim(),
      'distanciaKm': double.parse(distanciaKm.toStringAsFixed(2)),
      'tarifaNormalRd': tarifaNormalRd,
      'tarifaBaseBolaRd': tarifaBaseBolaRd,
      'ofertaMinRd': ofertaMinRd,
      'ofertaMaxRd': ofertaMaxRd,
      'fechaSalida': Timestamp.fromDate(fechaSalida),
      'montoSugeridoRd': montoSugeridoRd,
      'nota': nota.trim(),
      'pasajeros': pax,
      'estado': 'abierta',
      'ofertaAceptadaId': '',
      'comisionPorcentaje': PlataformaEconomia.comisionViajePorcentaje,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (preferidoNorm != null) 'tipoVehiculoPreferido': preferidoNorm,
    };
    final bool coordsOk = origenLat != null &&
        origenLon != null &&
        destinoLat != null &&
        destinoLon != null &&
        origenLat.isFinite &&
        origenLon.isFinite &&
        destinoLat.isFinite &&
        destinoLon.isFinite;
    if (coordsOk) {
      doc['origenLat'] = double.parse(origenLat.toStringAsFixed(6));
      doc['origenLon'] = double.parse(origenLon.toStringAsFixed(6));
      doc['destinoLat'] = double.parse(destinoLat.toStringAsFixed(6));
      doc['destinoLon'] = double.parse(destinoLon.toStringAsFixed(6));
    }
    final ref = await _col.add(doc);
    if (t == 'pedido' && coordsOk) {
      const int maxIntentos = 2;
      Object? lastErr;
      for (var intento = 1; intento <= maxIntentos; intento++) {
        try {
          debugPrint(
            '[BOLA_AHORRO] crearViajeEspejo intento=$intento/$maxIntentos bolaId=${ref.id}',
          );
          final String viajeIdEspejo = await ViajesRepo.crearViajePendiente(
            uidCliente: uid.trim(),
            origen: origen.trim(),
            destino: destino.trim(),
            latOrigen: origenLat,
            lonOrigen: origenLon,
            latDestino: destinoLat,
            lonDestino: destinoLon,
            fechaHora: fechaSalida,
            precio: montoSugeridoRd,
            metodoPago: 'Efectivo',
            tipoVehiculo: 'Bola Ahorro',
            idaYVuelta: false,
            distanciaKm: distanciaKm,
            tipoServicio: 'bola_ahorro',
            bolaPuebloId: ref.id,
            comisionPorcentajeViaje: PlataformaEconomia.comisionViajePorcentaje,
            tipoVehiculoSolicitadoOverride: preferidoNorm,
            vincularUsuarioCliente: false,
          );
          debugPrint(
            '[BOLA_AHORRO] crearViajeEspejo OK viajeId=$viajeIdEspejo bolaId=${ref.id}',
          );
          await ref.set(<String, dynamic>{
            'viajeEspejoId': viajeIdEspejo,
            'errorSync': false,
            'errorSyncViajeEspejo': FieldValue.delete(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          lastErr = null;
          break;
        } catch (e, st) {
          lastErr = e;
          debugPrint(
            '[BOLA_AHORRO] crearViajeEspejo FAIL intento=$intento bolaId=${ref.id} err=$e\n$st',
          );
          if (intento < maxIntentos) {
            await Future<void>.delayed(const Duration(milliseconds: 600));
          }
        }
      }
      if (lastErr != null) {
        await BolaPuebloFirestoreSync.marcarErrorSyncViajeEspejo(
          bolaId: ref.id,
          error: lastErr,
        );
      }
    }
    return ref.id;
  }

  static CollectionReference<Map<String, dynamic>> _ofertasCol(String bolaId) =>
      _col.doc(bolaId).collection('ofertas');

  static Stream<QuerySnapshot<Map<String, dynamic>>> streamOfertas(
      String bolaId) {
    return _ofertasCol(bolaId)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  /// Oferta/contraoferta propia aún pendiente en una bola abierta.
  static ({String id, Map<String, dynamic> data})? miOfertaPendienteVigente(
    QuerySnapshot<Map<String, dynamic>> snap,
    String uid,
  ) {
    final String u = uid.trim();
    if (u.isEmpty) return null;
    for (final QueryDocumentSnapshot<Map<String, dynamic>> d in snap.docs) {
      final Map<String, dynamic> m = d.data();
      if ((m['fromUid'] ?? '').toString().trim() != u) continue;
      if ((m['estado'] ?? '').toString().trim() != 'pendiente') continue;
      return (id: d.id, data: m);
    }
    return null;
  }

  static bool _esRolTaxista(String rol) {
    final String r = rol.trim().toLowerCase();
    return r == 'taxista' || r == 'driver';
  }

  static bool _esRolCliente(String rol) {
    final String r = rol.trim().toLowerCase();
    return r == 'cliente' || r.isEmpty;
  }

  static bool _esParticipanteBola(Map<String, dynamic> m, String uid) {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    final String ownerUid = (m['createdByUid'] ?? '').toString().trim();
    final String uidTx = (m['uidTaxista'] ?? '').toString().trim();
    final String uidCli = (m['uidCliente'] ?? '').toString().trim();
    return ownerUid == u || uidTx == u || uidCli == u;
  }

  /// Tablero visible para este usuario según rol y tipo de publicación.
  ///
  /// - [pedido] (cliente): lo ven taxistas y el dueño.
  /// - [oferta] (conductor): lo ven clientes y el dueño.
  ///
  /// Si el pedido trae [tipoVehiculoPreferido], solo lo ven taxistas con el mismo
  /// tipo registrado (misma regla que taxi). Sin ese campo, todos los taxistas bola
  /// lo ven (negociación abierta como hoy).
  static bool taxistaPuedeVerPedidoPorVehiculo(
    Map<String, dynamic> bolaData,
    Map<String, dynamic>? uData,
  ) {
    final String pref = (bolaData['tipoVehiculoPreferido'] ?? '')
        .toString()
        .trim();
    if (pref.isEmpty) return true;
    final String solicitado =
        TarifasTramosConfig.normalizarClaveVehiculo(pref);
    if (solicitado.isEmpty) return true;
    if (solicitado == 'motor') {
      return VehiculoSolicitadoPool.tipoConductorDesdeUsuario(uData) ==
          'motor';
    }
    return VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
      viajeData: <String, dynamic>{
        'tipoServicio': 'bola_ahorro',
        'tipoVehiculoSolicitado': solicitado,
      },
      tipoVehiculoConductor:
          VehiculoSolicitadoPool.tipoConductorDesdeUsuario(uData),
    );
  }

  static bool visibleEnTableroParaUsuario(
    Map<String, dynamic> m,
    String uid, {
    String? bolaId,
    String? rol,
    Map<String, dynamic>? usuarioData,
  }) {
    if (!visibleEnTablero(m, uid, bolaId: bolaId)) return false;

    final String u = uid.trim();
    if (u.isEmpty) return false;
    if (_esParticipanteBola(m, u)) return true;

    final String r = (rol ?? '').trim().toLowerCase();
    if (r == 'admin') return true;

    final String estado = (m['estado'] ?? '').toString().trim();
    if (estado == 'en_curso' || estado == 'acordada') return false;

    if (estado != 'abierta') return false;

    final String tipo = (m['tipo'] ?? '').toString().trim().toLowerCase();
    if (tipo == 'pedido') {
      if (!_esRolTaxista(r)) return false;
      return taxistaPuedeVerPedidoPorVehiculo(m, usuarioData);
    }
    if (tipo == 'oferta') return _esRolCliente(r) && !_esRolTaxista(r);
    return false;
  }

  static Future<void> _marcarOfertasRetiradas(
    Iterable<DocumentReference<Map<String, dynamic>>> refs,
  ) async {
    final List<DocumentReference<Map<String, dynamic>>> list =
        refs.toList(growable: false);
    if (list.isEmpty) return;
    final WriteBatch batch = FirebaseFirestore.instance.batch();
    for (final DocumentReference<Map<String, dynamic>> ref in list) {
      batch.update(ref, <String, dynamic>{
        'estado': 'retirada',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  static Future<void> _retirarOfertasPendientes({
    required String bolaId,
    required bool Function(Map<String, dynamic> m) match,
  }) async {
    final QuerySnapshot<Map<String, dynamic>> qs =
        await _ofertasCol(bolaId).where('estado', isEqualTo: 'pendiente').get();
    final List<DocumentReference<Map<String, dynamic>>> refs =
        <DocumentReference<Map<String, dynamic>>>[];
    for (final QueryDocumentSnapshot<Map<String, dynamic>> d in qs.docs) {
      if (match(d.data())) refs.add(d.reference);
    }
    await _marcarOfertasRetiradas(refs);
  }

  static Future<void> enviarOferta({
    required String bolaId,
    required String fromUid,
    required String fromNombre,
    required String fromRol,
    required double montoRd,
    String mensaje = '',
  }) async {
    if (bolaId.trim().isEmpty) throw Exception('Publicación inválida');
    if (fromUid.trim().isEmpty) throw Exception('Sesión inválida');
    if (montoRd <= 0) throw Exception('Monto inválido');
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('enviarOfertaBola');
      await callable.call(<String, dynamic>{
        'bolaId': bolaId.trim(),
        'fromNombre': fromNombre.trim(),
        'fromRol': fromRol.trim().toLowerCase(),
        'montoRd': double.parse(montoRd.toStringAsFixed(2)),
        'mensaje': mensaje.trim(),
      });
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) {
        throw Exception(msg);
      }
      throw Exception(e.code);
    }
  }

  /// Pedido publicado por el cliente: propone otro monto al conductor (quien ya envió una oferta).
  static Future<void> enviarContraofertaCliente({
    required String bolaId,
    required String clienteUid,
    required String clienteNombre,
    required String taxistaUid,
    String? respondiendoOfertaId,
    required double montoRd,
    String mensaje = '',
  }) async {
    if (bolaId.trim().isEmpty) throw Exception('Publicación inválida');
    if (clienteUid.trim().isEmpty) throw Exception('Sesión inválida');
    if (taxistaUid.trim().isEmpty) throw Exception('Conductor inválido');
    if (montoRd <= 0) throw Exception('Monto inválido');
    if (taxistaUid.trim() == clienteUid.trim()) {
      throw Exception('Contraoferta inválida.');
    }
    final pubSnap = await _col.doc(bolaId).get();
    if (!pubSnap.exists) throw Exception('Publicación no encontrada');
    final pub = pubSnap.data() ?? <String, dynamic>{};
    if ((pub['tipo'] ?? '').toString().trim().toLowerCase() != 'pedido') {
      throw Exception('Solo en pedidos del pasajero.');
    }
    if ((pub['createdByUid'] ?? '').toString() != clienteUid.trim()) {
      throw Exception('Solo quien publicó el pedido puede contraofertar.');
    }
    final double minRd = ((pub['ofertaMinRd'] ?? 0) as num).toDouble();
    final double maxRd = ((pub['ofertaMaxRd'] ?? 0) as num).toDouble();
    final msgContra = validarMontoContraofertaBola(
      montoRd,
      minRd: minRd,
      maxRd: maxRd,
    );
    if (msgContra != null) throw Exception(msgContra);
    final bool superaTope = contraofertaSuperaTopeSugerido(montoRd, maxRd);

    final String uidCli = clienteUid.trim();
    final String uidTx = taxistaUid.trim();
    await _retirarOfertasPendientes(
      bolaId: bolaId,
      match: (Map<String, dynamic> m) =>
          (m['fromUid'] ?? '').toString() == uidCli &&
          m['esContraofertaCliente'] == true &&
          (m['contraOfertaParaUid'] ?? '').toString() == uidTx,
    );

    await _ofertasCol(bolaId).add(<String, dynamic>{
      'fromUid': uidCli,
      'fromNombre':
          clienteNombre.trim().isEmpty ? 'Pasajero' : clienteNombre.trim(),
      'fromRol': 'cliente',
      'montoRd': double.parse(montoRd.toStringAsFixed(2)),
      'mensaje': mensaje.trim(),
      'estado': 'pendiente',
      'esContraofertaCliente': true,
      if (superaTope) 'superaTopeSugerido': true,
      'contraOfertaParaUid': uidTx,
      if (respondiendoOfertaId != null &&
          respondiendoOfertaId.trim().isNotEmpty)
        'respondiendoOfertaId': respondiendoOfertaId.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// «Voy para» (oferta del conductor): propone otro monto al pasajero.
  static Future<void> enviarContraofertaConductor({
    required String bolaId,
    required String conductorUid,
    required String conductorNombre,
    required String clienteUid,
    String? respondiendoOfertaId,
    required double montoRd,
    String mensaje = '',
  }) async {
    if (bolaId.trim().isEmpty) throw Exception('Publicación inválida');
    if (conductorUid.trim().isEmpty) throw Exception('Sesión inválida');
    if (clienteUid.trim().isEmpty) throw Exception('Pasajero inválido');
    if (montoRd <= 0) throw Exception('Monto inválido');
    if (conductorUid.trim() == clienteUid.trim()) {
      throw Exception('Contraoferta inválida.');
    }
    final pubSnap = await _col.doc(bolaId).get();
    if (!pubSnap.exists) throw Exception('Publicación no encontrada');
    final pub = pubSnap.data() ?? <String, dynamic>{};
    if ((pub['tipo'] ?? '').toString().trim().toLowerCase() != 'oferta') {
      throw Exception('Solo en publicaciones «Voy para» del conductor.');
    }
    if ((pub['createdByUid'] ?? '').toString() != conductorUid.trim()) {
      throw Exception('Solo quien publicó la ruta puede contraofertar.');
    }
    final double minRd = ((pub['ofertaMinRd'] ?? 0) as num).toDouble();
    final double maxRd = ((pub['ofertaMaxRd'] ?? 0) as num).toDouble();
    final msgContra = validarMontoContraofertaBola(
      montoRd,
      minRd: minRd,
      maxRd: maxRd,
    );
    if (msgContra != null) throw Exception(msgContra);
    final bool superaTope = contraofertaSuperaTopeSugerido(montoRd, maxRd);

    final String uidTx = conductorUid.trim();
    final String uidCli = clienteUid.trim();
    await _retirarOfertasPendientes(
      bolaId: bolaId,
      match: (Map<String, dynamic> m) =>
          (m['fromUid'] ?? '').toString() == uidTx &&
          m['esContraofertaConductor'] == true &&
          (m['contraOfertaParaUid'] ?? '').toString() == uidCli,
    );

    await _ofertasCol(bolaId).add(<String, dynamic>{
      'fromUid': uidTx,
      'fromNombre': conductorNombre.trim().isEmpty
          ? 'Conductor'
          : conductorNombre.trim(),
      'fromRol': 'taxista',
      'montoRd': double.parse(montoRd.toStringAsFixed(2)),
      'mensaje': mensaje.trim(),
      'estado': 'pendiente',
      'esContraofertaConductor': true,
      if (superaTope) 'superaTopeSugerido': true,
      'contraOfertaParaUid': uidCli,
      if (respondiendoOfertaId != null &&
          respondiendoOfertaId.trim().isNotEmpty)
        'respondiendoOfertaId': respondiendoOfertaId.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<BolaAceptarAcuerdoResult> _aceptarAcuerdoViaCallable({
    required String nombreCallable,
    required String bolaId,
    required String ofertaId,
  }) async {
    final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable(nombreCallable);
    final HttpsCallableResult result = await callable.call(<String, dynamic>{
      'bolaId': bolaId.trim(),
      'ofertaId': ofertaId.trim(),
    });
    final Object? raw = result.data;
    final Map<String, dynamic> map = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    if (map['ok'] != true || map['espejoSincronizado'] != true) {
      throw Exception(
        'No se pudo enlazar el viaje espejo. Volvé a tocar Aceptar.',
      );
    }
    await ViajesRepo.enlazarViajeEspejoBolaOperativo(bolaId: bolaId);
    return BolaAceptarAcuerdoResult(
      idempotent: map['idempotent'] == true,
      espejoSincronizado: true,
    );
  }

  /// Reintenta enlazar el viaje espejo tras un acuerdo (sin repetir aceptación).
  static Future<bool> reintentarEnlaceEspejoBola({
    required String bolaId,
  }) async {
    final String? linked =
        await ViajesRepo.enlazarViajeEspejoBolaOperativo(bolaId: bolaId);
    return linked != null && linked.trim().isNotEmpty;
  }

  /// Conductor acepta el monto que propuso el pasajero (contraoferta).
  static Future<BolaAceptarAcuerdoResult> aceptarContraofertaClienteBola({
    required String bolaId,
    required String ofertaId,
  }) async {
    if (bolaId.trim().isEmpty || ofertaId.trim().isEmpty) {
      throw Exception('Datos inválidos');
    }
    try {
      return await _aceptarAcuerdoViaCallable(
        nombreCallable: 'aceptarContraofertaClienteBola',
        bolaId: bolaId,
        ofertaId: ofertaId,
      );
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) {
        throw Exception(msg);
      }
      throw Exception(e.code);
    }
  }

  /// Pasajero acepta el monto que propuso el conductor (contraoferta en «Voy para»).
  static Future<BolaAceptarAcuerdoResult> aceptarContraofertaConductorBola({
    required String bolaId,
    required String ofertaId,
  }) async {
    if (bolaId.trim().isEmpty || ofertaId.trim().isEmpty) {
      throw Exception('Datos inválidos');
    }
    try {
      return await _aceptarAcuerdoViaCallable(
        nombreCallable: 'aceptarContraofertaConductorBola',
        bolaId: bolaId,
        ofertaId: ofertaId,
      );
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) {
        throw Exception(msg);
      }
      throw Exception(e.code);
    }
  }

  /// Pasajero no acepta la contraoferta del conductor; la publicación sigue abierta.
  static Future<void> rechazarContraofertaConductorBola({
    required String bolaId,
    required String ofertaId,
    String? motivo,
  }) async {
    if (bolaId.trim().isEmpty || ofertaId.trim().isEmpty) {
      throw Exception('Datos inválidos');
    }
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('rechazarContraofertaConductorBola');
      await callable.call(<String, dynamic>{
        'bolaId': bolaId.trim(),
        'ofertaId': ofertaId.trim(),
        if (motivo != null && motivo.trim().isNotEmpty) 'motivo': motivo.trim(),
      });
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) {
        throw Exception(msg);
      }
      throw Exception(e.code);
    }
  }

  /// Conductor no acepta la contraoferta; el pedido sigue abierto.
  static Future<void> rechazarContraofertaClienteBola({
    required String bolaId,
    required String ofertaId,
    String? motivo,
  }) async {
    if (bolaId.trim().isEmpty || ofertaId.trim().isEmpty) {
      throw Exception('Datos inválidos');
    }
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('rechazarContraofertaClienteBola');
      await callable.call(<String, dynamic>{
        'bolaId': bolaId.trim(),
        'ofertaId': ofertaId.trim(),
        if (motivo != null && motivo.trim().isNotEmpty) 'motivo': motivo.trim(),
      });
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) {
        throw Exception(msg);
      }
      throw Exception(e.code);
    }
  }

  /// Retirar una oferta o contraoferta propia pendiente.
  static Future<void> retirarMiOfertaPendiente({
    required String bolaId,
    required String ofertaId,
    required String uid,
  }) async {
    final ref = _ofertasCol(bolaId).doc(ofertaId.trim());
    final s = await ref.get();
    if (!s.exists) throw Exception('Oferta no encontrada');
    final m = s.data() ?? {};
    if ((m['fromUid'] ?? '').toString() != uid.trim()) {
      throw Exception('Solo podés retirar tus propias propuestas.');
    }
    if ((m['estado'] ?? '').toString() != 'pendiente') {
      throw Exception('Esta propuesta ya no está pendiente.');
    }
    await ref.update(<String, dynamic>{
      'estado': 'retirada',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Confirma el acuerdo vía Cloud Function (Admin SDK); el cliente no escribe el batch en Firestore.
  static Future<BolaAceptarAcuerdoResult> aceptarOferta({
    required String bolaId,
    required String ofertaId,
  }) async {
    if (bolaId.trim().isEmpty || ofertaId.trim().isEmpty) {
      throw Exception('Datos inválidos');
    }
    try {
      return await _aceptarAcuerdoViaCallable(
        nombreCallable: 'aceptarOfertaBola',
        bolaId: bolaId,
        ofertaId: ofertaId,
      );
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) {
        throw Exception(msg);
      }
      throw Exception(e.code);
    }
  }

  /// Dueño de la publicación descarta una propuesta pendiente (la bola sigue abierta; el ofertante puede reenviar).
  static Future<void> rechazarOfertaPublicador({
    required String bolaId,
    required String ofertaId,
  }) async {
    if (bolaId.trim().isEmpty || ofertaId.trim().isEmpty) {
      throw Exception('Datos inválidos');
    }
    final ref = _ofertasCol(bolaId).doc(ofertaId.trim());
    final s = await ref.get();
    if (!s.exists) throw Exception('Oferta no encontrada');
    final m = s.data() ?? {};
    if ((m['estado'] ?? '').toString() != 'pendiente') {
      throw Exception('Esta propuesta ya no está pendiente.');
    }
    await ref.update(<String, dynamic>{
      'estado': 'rechazada',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// ¿Se puede cancelar el acuerdo? (solo acordada, sin abordo ni PIN / en curso).
  static bool puedeCancelarAcuerdo(Map<String, dynamic> d) {
    final estado = (d['estado'] ?? '').toString().trim();
    if (estado != 'acordada') return false;
    if (d['pickupConfirmadoTaxista'] == true) return false;
    if (d['codigoVerificado'] == true) return false;
    return true;
  }

  static String mensajeCancelacionParaParticipante(
    Map<String, dynamic> d,
    String uid,
  ) {
    final String canceladaPor =
        (d['canceladaPor'] ?? '').toString().trim();
    final String uidTx = (d['uidTaxista'] ?? '').toString().trim();
    if (canceladaPor.isNotEmpty && canceladaPor == uid.trim()) {
      return 'Cancelaste el acuerdo.';
    }
    if (canceladaPor.isNotEmpty && canceladaPor == uidTx) {
      return 'El conductor canceló el acuerdo Bola Ahorro.';
    }
    if (canceladaPor.isNotEmpty) {
      return 'El pasajero canceló el acuerdo Bola Ahorro.';
    }
    return 'Este acuerdo fue cancelado.';
  }

  /// Cliente o taxista: cancelar el acuerdo antes de confirmar abordo (sin viaje en curso).
  static Future<void> cancelarAcuerdoAntesDeAbordo({
    required String bolaId,
    required String uidActor,
  }) async {
    final ref = _col.doc(bolaId.trim());
    final s = await ref.get();
    if (!s.exists) throw Exception('Publicación no encontrada');
    final d = s.data() ?? <String, dynamic>{};
    if (!puedeCancelarAcuerdo(d)) {
      final estado = (d['estado'] ?? '').toString();
      if (estado == 'en_curso') {
        throw Exception(
            'El traslado ya va hacia el destino. No se puede cancelar.');
      }
      if (d['pickupConfirmadoTaxista'] == true) {
        throw Exception(
            'Ya se registró el abordo. No se puede cancelar.');
      }
      if (d['codigoVerificado'] == true) {
        throw Exception('El traslado ya fue iniciado.');
      }
      throw Exception(
          'Solo se puede cancelar un acuerdo pendiente de iniciar.');
    }
    final actor = uidActor.trim();
    final createdBy = (d['createdByUid'] ?? '').toString();
    final uidTx = (d['uidTaxista'] ?? '').toString();
    final uidCli = (d['uidCliente'] ?? '').toString();
    if (actor != createdBy && actor != uidTx && actor != uidCli) {
      throw Exception('No podés cancelar este acuerdo.');
    }

    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('cancelarAcuerdoBolaPueblo');
      await callable.call(<String, dynamic>{'bolaId': bolaId.trim()});
      return;
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        debugPrint(
          '[BOLA_AHORRO] cancelarAcuerdo CF no disponible (${e.code}), fallback cliente',
        );
      } else {
        throw Exception(msg.isNotEmpty ? msg : e.code);
      }
    } catch (e) {
      debugPrint('[BOLA_AHORRO] cancelarAcuerdo CF error $e, fallback cliente');
    }

    await _eliminarBolaYOfertasEnCliente(bolaId);

    final String viajeEspejoId = (d['viajeEspejoId'] ?? '').toString().trim();
    if (viajeEspejoId.isNotEmpty) {
      try {
        await _db.collection('viajes').doc(viajeEspejoId).delete();
      } catch (e, st) {
        debugPrint(
          '[BOLA_AHORRO] eliminar espejo cancelar bola=$viajeEspejoId $e $st',
        );
      }
    }
    if (uidTx.isNotEmpty) await _limpiarViajeActivoIdUsuario(uidTx);
    if (uidCli.isNotEmpty) await _limpiarViajeActivoIdUsuario(uidCli);
    await _limpiarViajeActivoIdUsuario(actor);
  }

  /// Dueño retira publicación abierta (sin acuerdo): **borra** bola + ofertas en servidor.
  static Future<void> _eliminarBolaYOfertasEnCliente(String bolaId) async {
    final String bid = bolaId.trim();
    if (bid.isEmpty) return;
    final DocumentReference<Map<String, dynamic>> ref = _col.doc(bid);
    final QuerySnapshot<Map<String, dynamic>> ofertas =
        await ref.collection('ofertas').get();
    WriteBatch batch = _db.batch();
    int ops = 0;
    for (final QueryDocumentSnapshot<Map<String, dynamic>> d in ofertas.docs) {
      batch.delete(d.reference);
      ops++;
      if (ops >= 450) {
        await batch.commit();
        batch = _db.batch();
        ops = 0;
      }
    }
    batch.delete(ref);
    await batch.commit();
  }

  /// Dueño elimina publicación (abierta, cancelada o finalizada de prueba).
  static Future<void> eliminarPublicacionBolaDefinitiva({
    required String bolaId,
    required String uidActor,
  }) async {
    final ref = _col.doc(bolaId.trim());
    final s = await ref.get();
    if (!s.exists) return;
    final d = s.data() ?? <String, dynamic>{};
    final actor = uidActor.trim();
    final createdBy = (d['createdByUid'] ?? '').toString();
    if (actor != createdBy) {
      throw Exception('Solo quien publicó puede eliminar este viaje.');
    }
    final estado = (d['estado'] ?? '').toString();
    if (estado == 'acordada') {
      if (puedeCancelarAcuerdo(d)) {
        await cancelarAcuerdoAntesDeAbordo(bolaId: bolaId, uidActor: actor);
        return;
      }
      throw Exception(
        'Ya hay un acuerdo en curso. No se puede eliminar desde aquí.',
      );
    }
    if (estado == 'en_curso') {
      throw Exception('El traslado ya está en curso.');
    }
    await retirarPublicacionAbierta(bolaId: bolaId, uidActor: actor);
  }

  /// Dueño retira publicación abierta (sin acuerdo).
  static Future<void> retirarPublicacionAbierta({
    required String bolaId,
    required String uidActor,
  }) async {
    final ref = _col.doc(bolaId.trim());
    final s = await ref.get();
    if (!s.exists) throw Exception('Publicación no encontrada');
    final d = s.data() ?? <String, dynamic>{};
    final actor = uidActor.trim();
    final createdBy = (d['createdByUid'] ?? '').toString();
    if (actor != createdBy) {
      throw Exception('Solo quien publicó puede retirar la publicación.');
    }
    final estado = (d['estado'] ?? '').toString();
    if (estado != 'abierta' &&
        estado != 'cancelada' &&
        estado != 'finalizada') {
      if (estado == 'acordada') {
        throw Exception(
          'Ya hay un acuerdo. Usá «Cancelar acuerdo» si aún no subiste al vehículo.',
        );
      }
      throw Exception('Esta publicación no se puede eliminar desde aquí.');
    }
    if (estado == 'abierta') {
      final uidTx = (d['uidTaxista'] ?? '').toString();
      final uidCli = (d['uidCliente'] ?? '').toString();
      if (uidTx.isNotEmpty || uidCli.isNotEmpty) {
        throw Exception('Hay un acuerdo en curso. No se puede eliminar.');
      }
    }

    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('retirarPublicacionBolaPueblo');
      await callable.call(<String, dynamic>{'bolaId': bolaId.trim()});
      return;
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (e.code != 'unavailable' && e.code != 'deadline-exceeded') {
        throw Exception(msg.isNotEmpty ? msg : e.code);
      }
      debugPrint(
        '[BOLA_AHORRO] retirarPublicacion CF no disponible (${e.code}), fallback',
      );
    } catch (e) {
      debugPrint('[BOLA_AHORRO] retirarPublicacion CF error $e, fallback');
    }

    await _eliminarBolaYOfertasEnCliente(bolaId);

    final viajeEspejoId = (d['viajeEspejoId'] ?? '').toString().trim();
    if (viajeEspejoId.isNotEmpty) {
      try {
        await _db.collection('viajes').doc(viajeEspejoId).delete();
      } catch (e, st) {
        debugPrint(
          '[BOLA_AHORRO] eliminar espejo falló viaje=$viajeEspejoId $e $st',
        );
      }
    }
    await _limpiarViajeActivoIdUsuario(actor);
  }

  /// Taxista asignado: confirma en Firestore que el cliente ya subió (paso 2 del flujo).
  static Future<void> marcarPickupClienteAbordo({
    required String bolaId,
    required String uidTaxista,
  }) async {
    final ref = _col.doc(bolaId);
    final s = await ref.get();
    if (!s.exists) throw Exception('Publicación no encontrada');
    final d = s.data() ?? <String, dynamic>{};
    final String uidTx = (d['uidTaxista'] ?? '').toString();
    final String estado = (d['estado'] ?? '').toString();
    if (uidTx.isEmpty || uidTx != uidTaxista.trim()) {
      throw Exception('Solo el taxista asignado puede confirmar el abordo');
    }
    if (estado != 'acordada') {
      throw Exception(
          'Solo aplica mientras el acuerdo está pendiente de iniciar');
    }
    final String viajeEspejoId = (d['viajeEspejoId'] ?? '').toString().trim();
    debugPrint(
      '[BOLA_AHORRO] marcarPickupClienteAbordo bola=$bolaId espejo=$viajeEspejoId '
      'estadoBola=$estado uidTaxistaDoc=$uidTx callerUid=${uidTaxista.trim()}',
    );

    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('confirmarPickupClienteAbordoBola');
      await callable.call(<String, dynamic>{'bolaId': bolaId.trim()});
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) {
        throw Exception(msg);
      }
      throw Exception(e.code);
    }

    if (viajeEspejoId.isNotEmpty) {
      try {
        final vs = await _db.collection('viajes').doc(viajeEspejoId).get();
        final vd = vs.data();
        debugPrint(
          '[BOLA_AHORRO] viaje espejo antes sync: existe=${vs.exists} '
          'estado=${vd?['estado']} uidTaxistaViaje=${vd?['uidTaxista']}',
        );
      } catch (e, st) {
        debugPrint('[BOLA_AHORRO] lectura espejo para log falló: $e $st');
      }
      try {
        await ViajesRepo.marcarEnCaminoPickup(
          viajeId: viajeEspejoId,
          uidTaxista: uidTaxista.trim(),
        );
      } catch (e, st) {
        debugPrint(
          '[BOLA_AHORRO] marcarEnCaminoPickup espejo (ignorado si ya avanzó): $e $st',
        );
      }
      try {
        await ViajesRepo.marcarClienteAbordo(
          viajeId: viajeEspejoId,
          uidTaxista: uidTaxista.trim(),
        );
      } catch (e, st) {
        debugPrint(
          '[BOLA_AHORRO] marcarClienteAbordo espejo (ignorado si ya a bordo): $e $st',
        );
      }
    }
  }

  /// Tras abrir navegación al pickup: alinea `en_camino_pickup` en el viaje espejo si aplica.
  static Future<void> syncViajeEspejoCaminoPickupSiAplica({
    required String bolaId,
    required String uidTaxista,
  }) async {
    final ref = _col.doc(bolaId.trim());
    final s = await ref.get();
    if (!s.exists) return;
    final d = s.data() ?? <String, dynamic>{};
    final String viajeEspejoId = (d['viajeEspejoId'] ?? '').toString().trim();
    if (viajeEspejoId.isEmpty) return;
    try {
      await ViajesRepo.marcarEnCaminoPickup(
        viajeId: viajeEspejoId,
        uidTaxista: uidTaxista.trim(),
      );
    } catch (e) {
      debugPrint(
        '[BOLA_AHORRO] syncViajeEspejoCaminoPickupSiAplica (ignorado): $e',
      );
    }
  }

  static Future<void> marcarEnCurso({
    required String bolaId,
    required String uidActor,
    required String codigoIngresado,
  }) async {
    final ref = _col.doc(bolaId);
    final s = await ref.get();
    if (!s.exists) throw Exception('Publicación no encontrada');
    final d = s.data() ?? <String, dynamic>{};
    final String uidTx = (d['uidTaxista'] ?? '').toString();
    final String estado = (d['estado'] ?? '').toString();
    final String codigo = (d['codigoVerificacionBola'] ?? '').toString().trim();
    final Timestamp? codigoTs = d['codigoGeneradoEn'] as Timestamp?;
    final enteredDigits =
        codigoIngresado.replaceAll(RegExp(r'\D'), '');
    final codigoDigits = codigo.replaceAll(RegExp(r'\D'), '');
    if (uidTx.isEmpty) throw Exception('No hay taxista definido en el acuerdo');
    if (uidTx != uidActor.trim()) {
      throw Exception('Solo el taxista puede iniciar');
    }
    if (estado != 'acordada') {
      throw Exception('Solo se puede iniciar desde acordada');
    }
    // Bolas nuevas guardan `pickupConfirmadoTaxista` al acordar; las antiguas no tienen la clave.
    if (d.containsKey('pickupConfirmadoTaxista') &&
        d['pickupConfirmadoTaxista'] != true) {
      throw Exception(
          'Primero confirma en la app que el cliente está a bordo (paso 2).');
    }
    if (codigo.isEmpty) throw Exception('Código de verificación no disponible');
    if (codigoTs == null) {
      throw Exception('Código inválido. Reacuerda la bola.');
    }
    final DateTime venceEn = codigoTs.toDate().add(vigenciaCodigoInicio);
    if (DateTime.now().isAfter(venceEn)) {
      throw Exception(
          'Código vencido. Reacuerda la bola para generar uno nuevo.');
    }
    if (enteredDigits.isEmpty || enteredDigits != codigoDigits) {
      throw Exception('Código incorrecto. Pide el código al cliente.');
    }

    String viajeEspejoId = (d['viajeEspejoId'] ?? '').toString().trim();
    if (viajeEspejoId.isEmpty) {
      viajeEspejoId =
          (await ViajesRepo.enlazarViajeEspejoBolaOperativo(bolaId: bolaId)) ??
              '';
    } else {
      await ViajesRepo.enlazarViajeEspejoBolaOperativo(bolaId: bolaId);
    }
    if (viajeEspejoId.isNotEmpty) {
      try {
        await ViajesRepo.marcarClienteAbordo(
          viajeId: viajeEspejoId,
          uidTaxista: uidActor.trim(),
        );
      } catch (e, st) {
        debugPrint(
          '[BOLA_AHORRO] marcarClienteAbordo antes de PIN (continuar): $e $st',
        );
      }
      try {
        await ViajesRepo.iniciarViaje(
          viajeId: viajeEspejoId,
          uidTaxista: uidActor.trim(),
          pinVerificacion: enteredDigits,
        );
      } on FirebaseFunctionsException catch (e) {
        final msg = (e.message ?? '').trim();
        if (msg.isNotEmpty) throw Exception(msg);
        if (e.code == 'permission-denied') {
          throw Exception(
            'El viaje en la app no tiene asignado este conductor. '
            'Salí y volvé a abrir «Mi viaje» desde Bola Ahorro, o contactá soporte.',
          );
        }
        if (e.code == 'failed-precondition') {
          throw Exception(
            'Código de verificación inválido o viaje en estado incorrecto. '
            'El pasajero debe mostrarte el código de abordo de Bola (6 dígitos).',
          );
        }
        throw Exception(e.code);
      }
    }

    await ref.set(<String, dynamic>{
      'estado': 'en_curso',
      'estadoViajeBola': 'en_curso',
      'codigoVerificado': true,
      'codigoVerificadoEn': FieldValue.serverTimestamp(),
      'confirmacionTaxistaFinal': false,
      'confirmacionClienteFinal': false,
      'confirmacionTaxistaFinalEn': FieldValue.delete(),
      'confirmacionClienteFinalEn': FieldValue.delete(),
      'comisionAplicada': false,
      'inicioEn': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Cliente o taxista asignados: define cómo se pagará la bola al finalizar.
  /// Usa Cloud Function para evitar permission-denied por reglas de diff en Firestore.
  static Future<void> actualizarMetodoPagoBola({
    required String bolaId,
    required String uidActor,
    required String metodoPago,
  }) async {
    final String m = metodoPago.trim().toLowerCase();
    if (!metodosPagoBola.contains(m)) {
      throw Exception('Método de pago inválido');
    }
    final authUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (authUid.isEmpty || authUid != uidActor.trim()) {
      throw Exception('Sesión inválida para cambiar el pago');
    }
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('actualizarMetodoPagoBola');
      await callable.call(<String, dynamic>{
        'bolaId': bolaId.trim(),
        'metodoPago': m,
      });
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) throw Exception(msg);
      throw Exception(e.code);
    }
  }

  /// Cliente: reporta comprobante de transferencia tras cierre (CF servidor).
  static Future<void> reportarTransferenciaCliente({
    required String bolaId,
    required String comprobanteUrl,
  }) async {
    if (bolaId.trim().isEmpty || comprobanteUrl.trim().isEmpty) {
      throw Exception('Datos inválidos');
    }
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('reportarTransferenciaBolaClienteSeguro');
      await callable.call(<String, dynamic>{
        'bolaId': bolaId.trim(),
        'comprobanteUrl': comprobanteUrl.trim(),
      });
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) throw Exception(msg);
      throw Exception(e.code);
    }
  }

  /// Taxista: confirma que recibió la transferencia del pasajero.
  static Future<void> confirmarTransferenciaPorTaxista({
    required String bolaId,
  }) async {
    if (bolaId.trim().isEmpty) throw Exception('Publicación inválida');
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('confirmarTransferenciaBolaTaxistaSeguro');
      await callable.call(<String, dynamic>{'bolaId': bolaId.trim()});
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) throw Exception(msg);
      throw Exception(e.code);
    }
  }

  /// Confirmación de llegada: solo [Cloud Function finalizarBolaPueblo] (reglas bloquean cierre en cliente).
  static Future<void> confirmarFinalizacion({
    required String bolaId,
    required String uidActor,
  }) async {
    if (bolaId.trim().isEmpty) throw Exception('Publicación inválida');
    uidActor.trim(); // auth en servidor
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('finalizarBolaPueblo');
      await callable.call(<String, dynamic>{'bolaId': bolaId.trim()});
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').trim();
      if (msg.isNotEmpty) throw Exception(msg);
      throw Exception(e.code);
    }
  }

  static CollectionReference<Map<String, dynamic>> _mensajesBolaCol(
          String bolaId) =>
      _col.doc(bolaId).collection('mensajes_bola');

  /// Chat entre cliente y taxista asignados (no usa colección global `chats/` ligada a viajes).
  static Stream<QuerySnapshot<Map<String, dynamic>>> streamMensajesBola(
      String bolaId) {
    return _mensajesBolaCol(bolaId)
        .orderBy('ts', descending: true)
        .limit(120)
        .snapshots();
  }

  static Future<void> enviarMensajeBola({
    required String bolaId,
    required String deUid,
    required String texto,
  }) async {
    final t = texto.trim();
    if (bolaId.trim().isEmpty || deUid.trim().isEmpty || t.isEmpty) return;
    if (t.length > 4000) {
      throw Exception('Mensaje demasiado largo (máx. 4000 caracteres).');
    }
    await _mensajesBolaCol(bolaId).add(<String, dynamic>{
      'de': deUid.trim(),
      'texto': t,
      'ts': FieldValue.serverTimestamp(),
    });
  }
}
