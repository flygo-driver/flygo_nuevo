// lib/servicios/active_trip_service.dart
//
// Fuente única para saber si taxista o cliente tienen un viaje operativo activo
// (misma semántica que [ViajesRepo.getViajeActivoParaUsuario]).
//
// ignore_for_file: avoid_print

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:flygo_nuevo/servicios/cliente_shell_nav_bridge.dart';
import 'package:flygo_nuevo/servicios/corporativo_taxista_service.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/servicios/rai_local_read_cache.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';
import 'package:flygo_nuevo/utils/calculos/estados.dart';
import 'package:flygo_nuevo/servicios/bola_modo_operativo_policy.dart';
import 'package:flygo_nuevo/servicios/cliente_modo_viaje_policy.dart';
import 'package:flygo_nuevo/utils/viaje_pool_taxista_gate.dart';

/// Servicio central para shells y pantallas de “solicitud / home”.
class ActiveTripService {
  ActiveTripService._();

  /// TTL estándar del overlay de viaje en curso (cliente). Renovable con pulso.
  static const Duration kOverlayClienteViajeActivo = Duration(minutes: 5);

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Evita que el shell quite [ViajeEnCursoCliente] en el instante en que
  /// `viajeActivoId` ya se limpió pero aún corre factura / post-viaje.
  static int _mantenerOverlayViajeHastaMs = 0;
  static int _bloquearShellSinViajeHastaMs = 0;
  static int _forzarInicioClienteHastaMs = 0;
  static String _taxistaBloqueoCobroEfectivoViajeId = '';
  static int _taxistaBloqueoCobroEfectivoHastaMs = 0;

  /// Fuerza rebuild de [TaxistaShell] / [ClienteShell] tras aceptar viaje u overlay.
  static final ValueNotifier<int> shellRebuildTick = ValueNotifier<int>(0);

  static void notificarRebuildShell() {
    shellRebuildTick.value++;
  }

  /// Tras «Aceptar viaje»: evita que [TaxistaShell] vuelva al pool por snapshots
  /// intermedios (viajeActivoId antes que uidTaxista en el doc).
  static void bloquearShellTaxistaTrasAceptar(
    Duration duracion, {
    String? viajeId,
  }) {
    final int hasta = DateTime.now().add(duracion).millisecondsSinceEpoch;
    if (hasta > _bloquearShellSinViajeHastaMs) {
      _bloquearShellSinViajeHastaMs = hasta;
      print(
          '[VIAJE_ACTIVO] ActiveTripService.bloquearShellTaxistaTrasAceptar ${duracion.inSeconds}s');
    }
    final String vid = (viajeId ?? '').trim();
    if (vid.isNotEmpty) {
      _viajeOperativoTaxistaConocido = vid;
      final String? uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.trim().isNotEmpty) {
        unawaited(RaiLocalReadCache.rememberActiveTripId(uid, vid));
      }
    }
    mantenerOverlayViajeEnShell(duracion);
    notificarRebuildShell();
  }

  static bool get debeBloquearShellSinViajeTaxista =>
      DateTime.now().millisecondsSinceEpoch < _bloquearShellSinViajeHastaMs ||
      taxistaBloqueadoPorConfirmarCobroEfectivo;

  static void cancelarBloqueoShellTaxista() {
    _bloquearShellSinViajeHastaMs = 0;
  }

  /// Tras finalizar en efectivo: no pool ni otro viaje hasta «Ya cobré».
  static void bloquearShellTaxistaHastaCobroEfectivo(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _taxistaBloqueoCobroEfectivoViajeId = id;
    final int hasta = DateTime.now()
        .add(const Duration(hours: 8))
        .millisecondsSinceEpoch;
    _taxistaBloqueoCobroEfectivoHastaMs = hasta;
    if (hasta > _bloquearShellSinViajeHastaMs) {
      _bloquearShellSinViajeHastaMs = hasta;
    }
    print(
      '[VIAJE_ACTIVO] bloqueo cobro efectivo viaje=$id hasta confirmar chofer',
    );
    notificarRebuildShell();
  }

  static void liberarBloqueoCobroEfectivoTaxista() {
    if (_taxistaBloqueoCobroEfectivoViajeId.isEmpty) return;
    _taxistaBloqueoCobroEfectivoViajeId = '';
    _taxistaBloqueoCobroEfectivoHastaMs = 0;
    cancelarBloqueoShellTaxista();
    print('[VIAJE_ACTIVO] bloqueo cobro efectivo liberado');
    notificarRebuildShell();
  }

  static bool get taxistaBloqueadoPorConfirmarCobroEfectivo =>
      _taxistaBloqueoCobroEfectivoViajeId.isNotEmpty &&
      DateTime.now().millisecondsSinceEpoch <
          _taxistaBloqueoCobroEfectivoHastaMs;

  /// Mantiene el overlay de “viaje en curso” en el shell aunque el stream diga
  /// `false` (p. ej. transición a factura).
  static void mantenerOverlayViajeEnShell(Duration duracion) {
    if (suprimeOverlayReservaLejanaEnHome) {
      print(
        '[VIAJE_ACTIVO] mantenerOverlayViajeEnShell omitido (reserva lejana home)',
      );
      return;
    }
    final int hasta =
        DateTime.now().add(duracion).millisecondsSinceEpoch;
    final bool overlayTtlYaActivo = debeMantenerOverlayViajeEnShell;
    if (hasta > _mantenerOverlayViajeHastaMs) {
      _mantenerOverlayViajeHastaMs = hasta;
      print(
          '[VIAJE_ACTIVO] ActiveTripService.mantenerOverlayViajeEnShell ${duracion.inSeconds}s');
    }
    if (!(retomarClienteEnCurso && overlayTtlYaActivo)) {
      notificarRebuildShell();
    }
  }

  static bool get debeMantenerOverlayViajeEnShell {
    if (suprimeOverlayReservaLejanaEnHome) return false;
    return DateTime.now().millisecondsSinceEpoch < _mantenerOverlayViajeHastaMs;
  }

  static int _clienteFlujoSolicitudViajeDepth = 0;
  static int _clienteCreandoViajeDepth = 0;
  static int _clienteCreandoReservaProgramadaDepth = 0;

  /// Entre «Confirmar viaje» y navegación a [ViajeEnCursoCliente]: el shell no
  /// debe interpretar stream vacío como «volver al home».
  static bool get clienteCreandoViaje => _clienteCreandoViajeDepth > 0;

  static void marcarClienteCreandoViaje() {
    _clienteCreandoViajeDepth++;
    notificarRebuildShell();
    print('[VIAJE_ACTIVO] marcarClienteCreandoViaje depth=$_clienteCreandoViajeDepth');
  }

  static void desmarcarClienteCreandoViaje() {
    if (_clienteCreandoViajeDepth <= 0) return;
    _clienteCreandoViajeDepth--;
    notificarRebuildShell();
    print('[VIAJE_ACTIVO] desmarcarClienteCreandoViaje depth=$_clienteCreandoViajeDepth');
  }

  static void restablecerClienteCreandoViaje() {
    if (_clienteCreandoViajeDepth == 0) return;
    _clienteCreandoViajeDepth = 0;
    notificarRebuildShell();
  }

  /// Mientras `crearViajePendiente` arma una reserva futura: no forzar overlay.
  static bool get clienteCreandoReservaProgramada =>
      _clienteCreandoReservaProgramadaDepth > 0;

  static void marcarClienteCreandoReservaProgramada() {
    _clienteCreandoReservaProgramadaDepth++;
    notificarRebuildShell();
    print(
      '[VIAJE_ACTIVO] marcarClienteCreandoReservaProgramada '
      'depth=$_clienteCreandoReservaProgramadaDepth',
    );
  }

  static void desmarcarClienteCreandoReservaProgramada() {
    if (_clienteCreandoReservaProgramadaDepth <= 0) return;
    _clienteCreandoReservaProgramadaDepth--;
    notificarRebuildShell();
    print(
      '[VIAJE_ACTIVO] desmarcarClienteCreandoReservaProgramada '
      'depth=$_clienteCreandoReservaProgramadaDepth',
    );
  }

  /// Regla única para [ClienteShell]: no quitar overlay por stream intermedio.
  static bool clienteShellMantenerEntradaViajePeseAStreamInactivo() {
    if (clienteCreandoReservaProgramada) return false;
    return clienteCreandoViaje ||
        clienteBlindajeEntradaViajeEnCurso ||
        retomarClienteEnCurso ||
        (debeMantenerOverlayViajeEnShell &&
            viajeOperativoClienteConocido.isNotEmpty);
  }

  /// Tras confirmar: evita que stream/bootstrap/`irAlInicio` manden al home ~minutos.
  static int _clienteBlindajeEntradaCursoHastaMs = 0;
  static const Duration kClienteBlindajeEntradaCurso = Duration(minutes: 5);

  static bool get clienteBlindajeEntradaViajeEnCurso =>
      DateTime.now().millisecondsSinceEpoch <
      _clienteBlindajeEntradaCursoHastaMs;

  static void _armarBlindajeEntradaViajeEnCurso() {
    _clienteBlindajeEntradaCursoHastaMs = DateTime.now()
        .add(kClienteBlindajeEntradaCurso)
        .millisecondsSinceEpoch;
    print('[VIAJE_ACTIVO] blindaje entrada viaje en curso ON');
  }

  static void cerrarBlindajeEntradaViajeEnCurso() {
    if (_clienteBlindajeEntradaCursoHastaMs == 0) return;
    _clienteBlindajeEntradaCursoHastaMs = 0;
    print('[VIAJE_ACTIVO] blindaje entrada viaje en curso OFF');
  }

  /// Cliente en [ProgramarViaje] / cotización: no robar pantalla con overlay de viaje activo.
  static bool get clienteSuprimirOverlayViajeActivo =>
      _clienteFlujoSolicitudViajeDepth > 0;

  static void entrarClienteFlujoSolicitudViaje() {
    _clienteFlujoSolicitudViajeDepth++;
    notificarRebuildShell();
  }

  static void salirClienteFlujoSolicitudViaje() {
    if (_clienteFlujoSolicitudViajeDepth <= 0) return;
    _clienteFlujoSolicitudViajeDepth--;
    notificarRebuildShell();
  }

  /// Tras «Confirmar viaje»: [ProgramarViaje] puede seguir en la pila del tab;
  /// sin esto el shell no muestra overlay aunque [mantenerOverlayViajeEnShell].
  static void restablecerClienteFlujoSolicitudViaje() {
    if (_clienteFlujoSolicitudViajeDepth == 0) return;
    _clienteFlujoSolicitudViajeDepth = 0;
    notificarRebuildShell();
    print(
      '[VIAJE_ACTIVO] restablecerClienteFlujoSolicitudViaje → overlay permitido',
    );
  }

  /// Justo tras crear el viaje: permite overlay **antes** del primer `await` de
  /// navegación (mientras [ProgramarViaje] sigue contando como «cotización»).
  static void clientePrepararEntradaViajeEnCursoTrasConfirmar(
    String viajeId, {
    Map<String, dynamic>? docHint,
  }) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    if (flujoPostViajeClienteActivo &&
        _flujoPostViajeClienteViajeId.isNotEmpty &&
        _flujoPostViajeClienteViajeId != id) {
      cerrarFlujoPostViajeCliente();
    }
    final Map<String, dynamic>? d =
        docHint ?? peekResumenViajeCliente(id);
    if (d != null &&
        ViajePoolTaxistaGate.clienteDocIndicaConfirmacionReservaNoOverlay(d)) {
      sembrarBootstrapViajeCliente(id, d);
      liberarReservaProgramadaLejanaEnHome(
        viajeId: id,
        docHint: d,
        salidaReservaExplicita: true,
      );
      print(
        '[VIAJE_ACTIVO] clientePrepararEntradaViajeEnCursoTrasConfirmar '
        'skip reserva/confirmación id=$id',
      );
      return;
    }
    cancelarSupresionOverlayReservaLejanaEnHome();
    _retomarClienteEnCurso = true;
    _armarBlindajeEntradaViajeEnCurso();
    restablecerClienteFlujoSolicitudViaje();
    prepararOverlayViajeOperativoCliente(id, docHint: d);
    ClienteShellNavBridge.mostrarViajeEnCursoEnShell();
    print(
      '[VIAJE_ACTIVO] clientePrepararEntradaViajeEnCursoTrasConfirmar id=$id',
    );
  }

  /// Libera el modo “pantalla completa viaje” (p. ej. al abrir post-viaje o volver al home).
  /// Sin esto, [ClienteShell] puede seguir mostrando [ViajeEnCursoCliente] ~90s aunque el viaje ya cerró.
  static void cancelarMantenimientoOverlayViaje({bool forzar = false}) {
    if (clienteBlindajeEntradaViajeEnCurso) {
      print(
        '[VIAJE_ACTIVO] cancelarMantenimientoOverlay omitido (blindaje entrada)'
        '${forzar ? ", forzar ignorado" : ""}',
      );
      return;
    }
    if (forzar) {
      _retomarClienteEnCurso = false;
    }
    _mantenerOverlayViajeHastaMs = 0;
    _bloquearShellSinViajeHastaMs = 0;
    notificarRebuildShell();
  }

  static Future<void> _limpiarViajeActivoFirestore(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) return;
    try {
      await _db.collection('usuarios').doc(u).set({
        'viajeActivoId': '',
        'siguienteViajeId': '',
        'updatedAt': FieldValue.serverTimestamp(),
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      print('[VIAJE_ACTIVO] limpiar viajeActivoId error: $e');
    }
  }

  /// Antes de [NavigationService.irAlInicioCliente]: quita overlay y, si corresponde,
  /// limpia `viajeActivoId` para que el shell no vuelva a abrir turismo / viaje en curso.
  static Future<void> prepararSalidaClienteAlInicio({
    required String uid,
    String? viajeId,
    bool forzarLimpieza = false,
    bool salidaReservaProgramada = false,
  }) async {
    if (!forzarLimpieza &&
        !salidaReservaProgramada &&
        clienteBlindajeEntradaViajeEnCurso) {
      print(
        '[VIAJE_ACTIVO] prepararSalidaClienteAlInicio omitido (blindaje entrada)',
      );
      return;
    }
    cancelarMantenimientoOverlayViaje(forzar: forzarLimpieza);
    final String u = uid.trim();
    if (u.isEmpty) {
      notificarRebuildShell();
      return;
    }

    try {
      final DocumentSnapshot<Map<String, dynamic>> userSnap =
          await _db.collection('usuarios').doc(u).get();
      final String activo =
          (userSnap.data()?['viajeActivoId'] ?? '').toString().trim();
      if (activo.isEmpty) {
        notificarRebuildShell();
        return;
      }

      final String? vid = viajeId?.trim();
      if (!forzarLimpieza &&
          vid != null &&
          vid.isNotEmpty &&
          activo != vid) {
        notificarRebuildShell();
        return;
      }

      bool debeLimpiar = forzarLimpieza;
      if (!debeLimpiar) {
        final DocumentSnapshot<Map<String, dynamic>> vSnap =
            await _db.collection('viajes').doc(activo).get();
        if (!vSnap.exists) {
          debeLimpiar = true;
        } else {
          final Map<String, dynamic> d = vSnap.data() ?? <String, dynamic>{};
          final String st =
              EstadosViaje.normalizar((d['estado'] ?? '').toString());
          debeLimpiar =
              d['completado'] == true || EstadosViaje.esTerminal(st);
        }
      }

      if (debeLimpiar) {
        await _limpiarViajeActivoFirestore(u);
      }
    } catch (e) {
      print('[VIAJE_ACTIVO] prepararSalidaClienteAlInicio error: $e');
    }
    notificarRebuildShell();
  }

  /// Tras «Volver al inicio»: el stream no debe reabrir viaje en curso aunque
  /// `viajeActivoId` tarde en limpiarse en Firestore.
  static void forzarInicioClienteShell({
    Duration duracion = const Duration(seconds: 120),
  }) {
    final int hasta = DateTime.now().add(duracion).millisecondsSinceEpoch;
    if (hasta > _forzarInicioClienteHastaMs) {
      _forzarInicioClienteHastaMs = hasta;
    }
    cancelarMantenimientoOverlayViaje();
    print(
        '[VIAJE_ACTIVO] ActiveTripService.forzarInicioClienteShell ${duracion.inSeconds}s');
  }

  static bool get debeForzarInicioClienteShell =>
      DateTime.now().millisecondsSinceEpoch < _forzarInicioClienteHastaMs;

  static void cancelarForzarInicioClienteShell() {
    _forzarInicioClienteHastaMs = 0;
  }

  /// Indica si el cliente ya está en seguimiento (overlay, pantalla montada o ruta).
  static bool clienteYaEstaEnViajeEnCurso({
    required bool overlayActivo,
    required bool pantallaViajeMontada,
    required bool rutaNombradaEsViaje,
  }) {
    return overlayActivo || pantallaViajeMontada || rutaNombradaEsViaje;
  }

  /// Documento del viaje activo, o `null`.
  static Future<DocumentSnapshot<Map<String, dynamic>>?> obtenerDocumentoViajeActivo(
      String uid) {
    return ViajesRepo.getViajeActivoParaUsuario(uid);
  }

  /// Cliente o taxista con viaje operativo (viajeActivoId + doc, o query como en pool).
  static Future<bool> usuarioTieneViajeEnSeguimiento(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    try {
      final DocumentSnapshot<Map<String, dynamic>> userSnap =
          await _db.collection('usuarios').doc(u).get();
      final String vid =
          (userSnap.data()?['viajeActivoId'] ?? '').toString().trim();
      if (vid.isNotEmpty) {
        if (viajeClienteDescartadoEnSesion(vid)) return false;
        final bool porActivoId = await _viajeEnSeguimientoDesdeDocId(vid, u);
        if (porActivoId) return true;
      }
    } catch (e) {
      print('[VIAJE_ACTIVO] usuarioTieneViajeEnSeguimiento viajeActivoId: $e');
    }
    return _usuarioTieneViajeEnSeguimientoPorQuery(u);
  }

  /// Misma búsqueda que [ViajesRepo.getViajeActivoParaUsuario] cuando el GET
  /// directo al doc falla (p. ej. `permission-denied` transitorio en cold start).
  static Future<bool> _usuarioTieneViajeEnSeguimientoPorQuery(String u) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>>? doc =
          await ViajesRepo.getViajeActivoParaUsuario(u);
      if (doc == null || !doc.exists) return false;
      if (viajeClienteDescartadoEnSesion(doc.id)) return false;
      if (await ViajesRepo.viajeQueryMatchEsFantasmaParaCliente(doc.id)) {
        print(
          '[VIAJE_ACTIVO] usuarioTieneViajeEnSeguimiento skip fantasma id=${doc.id}',
        );
        return false;
      }
      final Map<String, dynamic> d = doc.data() ?? <String, dynamic>{};
      if (!_usuarioParticipaViajeDoc(d, u)) return false;
      if (!viajeDocCuentaComoSeguimientoParaUsuario(d, u)) {
        return false;
      }
      final String st =
          EstadosViaje.normalizar((d['estado'] ?? '').toString());
      if (d['completado'] == true || EstadosViaje.esTerminal(st)) {
        return false;
      }
      unawaited(RaiLocalReadCache.rememberActiveTripId(u, doc.id));
      final bool esCliente =
          (d['uidCliente'] ?? '').toString().trim() == u ||
          (d['clienteId'] ?? '').toString().trim() == u;
      if (esCliente) {
        unawaited(repararViajeActivoClienteSiHuerfano(u, viajeIdHint: doc.id));
      } else {
        registrarViajeOperativoTaxista(doc.id);
      }
      print(
        '[VIAJE_ACTIVO] usuarioTieneViajeEnSeguimiento query match id=${doc.id}',
      );
      return true;
    } catch (e) {
      print('[VIAJE_ACTIVO] usuarioTieneViajeEnSeguimiento query fallback: $e');
      return false;
    }
  }

  static Future<bool> _viajeEnSeguimientoDesdeDocId(String vid, String uid) async {
    for (int i = 0; i < 12; i++) {
      try {
        final DocumentSnapshot<Map<String, dynamic>> vSnap =
            await _db.collection('viajes').doc(vid).get(
                  i == 0
                      ? const GetOptions()
                      : const GetOptions(source: Source.server),
                );
        if (!vSnap.exists) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          continue;
        }
        final Map<String, dynamic> d = vSnap.data() ?? <String, dynamic>{};
        if (!_usuarioParticipaViajeDoc(d, uid)) {
          final String t1 = (d['uidTaxista'] ?? '').toString().trim();
          final String t2 = (d['taxistaId'] ?? '').toString().trim();
          if (t1.isEmpty && t2.isEmpty) {
            await Future<void>.delayed(const Duration(milliseconds: 250));
            continue;
          }
          return false;
        }
        if (!ViajePoolTaxistaGate.viajeDocDebeMostrarOverlayShell(d, uid)) {
          return false;
        }
        final String st =
            EstadosViaje.normalizar((d['estado'] ?? '').toString());
        if (d['completado'] == true || EstadosViaje.esTerminal(st)) {
          return false;
        }
        return true;
      } catch (e) {
        if (_esFirestorePermisoDenegado(e)) {
          if (viajeClienteDescartadoEnSesion(vid)) return false;
          if (await ViajesRepo.viajeDocAusenteOInaccesibleParaCliente(vid)) {
            return false;
          }
          return _usuarioTieneViajeEnSeguimientoPorQuery(uid);
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    if (debeBloquearShellSinViajeTaxista) return true;
    return _usuarioTieneViajeEnSeguimientoPorQuery(uid);
  }

  static bool _esFirestorePermisoDenegado(Object e) {
    if (e is FirebaseException) {
      return e.code == 'permission-denied' || e.code == 'permission_denied';
    }
    final String s = e.toString().toLowerCase();
    return s.contains('permission-denied') || s.contains('permission_denied');
  }

  static bool _usuarioParticipaViajeDoc(Map<String, dynamic> d, String uid) {
    final String u = uid.trim();
    final String c1 = (d['uidCliente'] ?? '').toString().trim();
    final String c2 = (d['clienteId'] ?? '').toString().trim();
    final String t1 = (d['uidTaxista'] ?? '').toString().trim();
    final String t2 = (d['taxistaId'] ?? '').toString().trim();
    if (c1 == u || c2 == u || t1 == u || t2 == u) return true;
    return CorporativoTaxistaService.esViajeCorporativoAsignado(d, u);
  }

  /// Misma lógica relajada que [ViajesRepo.getViajeActivoParaUsuario] al
  /// aceptar un doc devuelto por query (p. ej. `canceladoPor` legado + en_curso).
  static bool viajeDocCuentaComoSeguimientoParaUsuario(
    Map<String, dynamic> d,
    String uid,
  ) {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    if (!_usuarioParticipaViajeDoc(d, u)) return false;
    final String st =
        EstadosViaje.normalizar((d['estado'] ?? '').toString());
    if (d['completado'] == true || EstadosViaje.esTerminal(st)) {
      return false;
    }
    final ClienteModoPantalla modo = ClienteModoViajePolicy.resolver(
      viajeDoc: d,
      uidCliente: u,
      intencion: ClienteModoViajeIntencion.streamOverlay,
    );
    if (modo == ClienteModoPantalla.reservaEspera ||
        modo == ClienteModoPantalla.homeLibre ||
        modo == ClienteModoPantalla.postViaje) {
      return false;
    }
    if (modo == ClienteModoPantalla.turismoEspera) {
      return true;
    }
    if (ViajePoolTaxistaGate.viajeDocDebeMostrarOverlayShell(d, u)) {
      return true;
    }
    if (EstadosViaje.activos.contains(st)) return true;
    return false;
  }

  /// Cliente con viaje operativo (viajeActivoId + doc, o query cuando GET falla).
  static Future<bool> clienteTieneViajeEnSeguimiento(String uid) async {
    return usuarioTieneViajeEnSeguimiento(uid);
  }

  /// `true` si hay un viaje activo verificado en servidor (cliente o taxista).
  static Future<bool> tieneViajeActivo(String uid) async {
    final u = uid.trim();
    if (u.isEmpty) return false;
    if (debeForzarInicioClienteShell && flujoPostViajeClienteActivo) {
      print(
          '[VIAJE_ACTIVO] ActiveTripService.tieneViajeActivo($u) → false (post-viaje)');
      return false;
    }
    final bool ok = await usuarioTieneViajeEnSeguimiento(u);
    print('[VIAJE_ACTIVO] ActiveTripService.tieneViajeActivo($u) → $ok');
    return ok;
  }

  /// Cliente/taxista: ¿mostrar overlay operativo? Derivado de [ClienteModoViajePolicy] en cliente.
  static Stream<bool> streamDeberiaMostrarOverlayOperativo(String uid) {
    final String u = uid.trim();
    if (u.isEmpty) return Stream<bool>.value(false);

    return _db.collection('usuarios').doc(u).snapshots().asyncExpand(
      (DocumentSnapshot<Map<String, dynamic>> userSnap) {
        final String vid =
            (userSnap.data()?['viajeActivoId'] ?? '').toString().trim();

        return Stream<bool>.multi((MultiStreamController<bool> controller) {
          Timer? debounceEmit;

          Future<void> emit() async {
            if (controller.isClosed) return;
            final bool ok = await _evalTieneViajeActivoStream(u);
            if (!controller.isClosed) {
              controller.add(ok);
            }
          }

          void scheduleEmit({bool immediate = false}) {
            if (immediate) {
              debounceEmit?.cancel();
              unawaited(emit());
              return;
            }
            debounceEmit?.cancel();
            debounceEmit = Timer(const Duration(milliseconds: 750), () {
              unawaited(emit());
            });
          }

          void onShellTick() => scheduleEmit();

          shellRebuildTick.addListener(onShellTick);
          StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? subViaje;
          // Cada snapshot del viaje (p. ej. latTaxista) no debe revalidar pool en bucle
          // mientras el cliente ya está en [ViajeEnCursoCliente] (atasca el sheet).
          final bool omitirSnapViaje =
              retomarClienteEnCurso && !flujoPostViajeClienteActivo;
          if (vid.isNotEmpty && !omitirSnapViaje) {
            subViaje = _db
                .collection('viajes')
                .doc(vid)
                .snapshots()
                .listen((_) => scheduleEmit());
          }

          scheduleEmit(immediate: true);

          controller.onCancel = () async {
            debounceEmit?.cancel();
            shellRebuildTick.removeListener(onShellTick);
            await subViaje?.cancel();
          };
        });
      },
    ).distinct();
  }

  /// Alias histórico (taxista + cliente); preferir [streamDeberiaMostrarOverlayOperativo].
  static Stream<bool> streamTieneViajeActivo(String uid) =>
      streamDeberiaMostrarOverlayOperativo(uid);

  static Future<bool> _evalTieneViajeActivoStream(String u) async {
    if (clienteCreandoReservaProgramada) {
      print(
        '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
        '→ false (creando reserva programada)',
      );
      return false;
    }
    if (await _overlaySuprimidoParaReservaLejanaEnHome(u)) {
      print(
        '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
        '→ false (reserva lejana en home, overlay suprimido)',
      );
      return false;
    }
    if (clienteShellMantenerEntradaViajePeseAStreamInactivo() &&
        viajeOperativoClienteConocido.trim().isNotEmpty) {
      final String op = viajeOperativoClienteConocido.trim();
      final Map<String, dynamic>? peek = peekResumenViajeCliente(op);
      if (peek != null &&
          ClienteModoViajePolicy.esReservaEspera(
            viajeDoc: peek,
            uidCliente: u,
          )) {
        liberarReservaProgramadaLejanaEnHome(viajeId: op, docHint: peek);
        ClienteShellNavBridge.ocultarViajeEnCursoEnShell();
        return false;
      }
      return true;
    }
    if (clienteSuprimirOverlayViajeActivo) {
      print(
        '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
        '→ false (flujo solicitud / cotización)',
      );
      return false;
    }
    if (retomarClienteEnCurso &&
        !flujoPostViajeClienteActivo &&
        _viajeOperativoClienteConocido.trim().isNotEmpty) {
      return true;
    }
    final String opConocido = _viajeOperativoClienteConocido.trim();
    if (opConocido.isNotEmpty &&
        !viajeClienteDescartadoEnSesion(opConocido)) {
      final Map<String, dynamic>? peek = peekResumenViajeCliente(opConocido);
      if (peek != null &&
          ViajePoolTaxistaGate.esViajeEspejoBolaParaFlujo(peek) &&
          BolaModoOperativoPolicy.espejoListo(peek)) {
        return true;
      }
    }
    if (debeForzarInicioClienteShell && flujoPostViajeClienteActivo) {
      print(
          '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) → false (post-viaje)');
      return false;
    }
    if (debeMantenerOverlayViajeEnShell || debeBloquearShellSinViajeTaxista) {
      try {
        final uSnap = await _db.collection('usuarios').doc(u).get();
        final vid =
            (uSnap.data()?['viajeActivoId'] ?? '').toString().trim();
        if (vid.isNotEmpty) {
          final vSnap = await _db.collection('viajes').doc(vid).get();
          final d = vSnap.data() ?? <String, dynamic>{};
          if (CorporativoTaxistaService.corpAsignadoUsaPantallaPropia(d, u)) {
            cancelarBloqueoShellTaxista();
            cancelarMantenimientoOverlayViaje();
            unawaited(RaiLocalReadCache.clearActiveTripId(u));
            print(
              '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
              '→ false (corp, sin overlay)',
            );
            return false;
          }
        }
      } catch (_) {}
      final String? corpOp =
          await CorporativoTaxistaService.idViajeCorporativoOperativoParaChofer(
        u,
      );
      if (corpOp != null && corpOp.isNotEmpty) {
        cancelarBloqueoShellTaxista();
        cancelarMantenimientoOverlayViaje();
        unawaited(RaiLocalReadCache.clearActiveTripId(u));
        print(
          '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
          '→ false (corp operativo, sin overlay)',
        );
        return false;
      }
      final String? corpInfo =
          await CorporativoTaxistaService.idViajeCorporativoInformativoParaChofer(
        u,
      );
      if (corpInfo != null && corpInfo.isNotEmpty) {
        cancelarBloqueoShellTaxista();
        cancelarMantenimientoOverlayViaje();
        unawaited(RaiLocalReadCache.clearActiveTripId(u));
        print(
          '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
          '→ false (corp informativo, sin overlay)',
        );
        return false;
      }
      final bool pool = await usuarioTieneViajeEnSeguimiento(u);
      if (!pool) {
        if (debeBloquearShellSinViajeTaxista ||
            debeMantenerOverlayViajeEnShell) {
          for (int i = 0; i < 10; i++) {
            await Future<void>.delayed(
              Duration(milliseconds: 60 * (i + 1)),
            );
            if (await usuarioTieneViajeEnSeguimiento(u)) {
              print(
                '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
                '→ true (overlay/bloqueo + pool tras retry)',
              );
              return true;
            }
          }
        }
        // Cliente ya está en ViajeEnCurso: un snapshot vacío / permission-denied
        // NO debe cancelar overlay ni mandar al Home (p. ej. al aceptar el taxista).
        if (retomarClienteEnCurso && !flujoPostViajeClienteActivo) {
          print(
            '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
            '→ true (pantalla viaje montada, snapshot transitorio)',
          );
          return true;
        }
        if (retomarTaxistaEnCurso && debeBloquearShellSinViajeTaxista) {
          print(
            '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
            '→ true (taxista en curso montado, snapshot transitorio)',
          );
          return true;
        }
        if (debeBloquearShellSinViajeTaxista) {
          final String conocido = _viajeOperativoTaxistaConocido.trim();
          if (conocido.isNotEmpty) {
            print(
              '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
              '→ true (bloqueo taxista + viaje conocido)',
            );
            return true;
          }
          try {
            final String? cached =
                await RaiLocalReadCache.lastKnownActiveTripId(u);
            if ((cached ?? '').trim().isNotEmpty) {
              print(
                '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
                '→ true (bloqueo taxista + caché)',
              );
              return true;
            }
          } catch (_) {}
          print(
            '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
            '→ true (bloqueo taxista tras aceptar, pool transitorio)',
          );
          return true;
        }
        cancelarBloqueoShellTaxista();
        cancelarMantenimientoOverlayViaje();
        unawaited(RaiLocalReadCache.clearActiveTripId(u));
        print(
          '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
          '→ false (overlay/bloqueo sin viaje pool)',
        );
        return false;
      }
      print(
          '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) → true (overlay/bloqueo + pool)');
      return true;
    }
    final bool ok = await usuarioTieneViajeEnSeguimiento(u);
    if (!ok) {
      final bool porQuery = await _usuarioTieneViajeEnSeguimientoPorQuery(u);
      if (porQuery) {
        mantenerOverlayViajeEnShell(kOverlayClienteViajeActivo);
        notificarRebuildShell();
        print(
          '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
          '→ true (query cold start)',
        );
        return true;
      }
      // Viaje en curso montado: no mandar al Home por permission-denied / snapshot vacío
      // cuando el TTL del overlay ya expiró en viajes largos.
      if (retomarClienteEnCurso && !flujoPostViajeClienteActivo) {
        mantenerOverlayViajeEnShell(kOverlayClienteViajeActivo);
        print(
          '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
          '→ true (pantalla montada, pool transitorio sin overlay TTL)',
        );
        return true;
      }
    }
    print('[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) → $ok');
    if (ok) {
      final String vid = (await _db.collection('usuarios').doc(u).get())
              .data()?['viajeActivoId']
              ?.toString()
              .trim() ??
          '';
      if (vid.isNotEmpty && viajeClienteDescartadoEnSesion(vid)) {
        print(
          '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
          '→ false (viaje descartado en sesión)',
        );
        return false;
      }
      if (vid.isNotEmpty) {
        try {
          final vSnap = await _db.collection('viajes').doc(vid).get();
          final d = vSnap.data() ?? <String, dynamic>{};
          if (CorporativoTaxistaService.corpAsignadoUsaPantallaPropia(d, u)) {
            cancelarBloqueoShellTaxista();
            cancelarMantenimientoOverlayViaje();
            unawaited(RaiLocalReadCache.clearActiveTripId(u));
            print(
              '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
              '→ false (corp en seguimiento, sin overlay)',
            );
            return false;
          }
          if (ClienteModoViajePolicy.esReservaEspera(
            viajeDoc: d,
            uidCliente: u,
          )) {
            liberarReservaProgramadaLejanaEnHome(
              viajeId: vid,
              docHint: d,
              salidaReservaExplicita: true,
            );
            sembrarBootstrapViajeCliente(vid, d);
            print(
              '[VIAJE_ACTIVO] ActiveTripService.streamTieneViajeActivo($u) '
              '→ false (reserva programada, sin overlay)',
            );
            return false;
          }
          if (CorporativoTaxistaService.esViajeCorporativoAsignado(d, u) &&
              CorporativoTaxistaService.esModoInformativo(d)) {
            unawaited(RaiLocalReadCache.clearActiveTripId(u));
          } else {
            unawaited(RaiLocalReadCache.rememberActiveTripId(u, vid));
          }
        } catch (_) {
          unawaited(RaiLocalReadCache.rememberActiveTripId(u, vid));
        }
      }
    }
    return ok;
  }

  // --- Cliente: pausa voluntaria, post-viaje, bootstrap --------------------

  static const Duration kFlujoPostViajeClienteDuracion =
      Duration(minutes: 20);

  static String _flujoPostViajeClienteViajeId = '';
  static String _viajeOperativoClienteConocido = '';
  static String _viajeIdPausaVoluntariaCliente = '';
  static String _forzarInicioClienteShellForzadoViajeId = '';
  static int _retomarClienteGeneracion = 0;
  static bool _retomarClienteEnCurso = false;
  static int _bannerPausaGraciaHastaMs = 0;
  static int _suprimirOverlayReservaLejanaEnHomeHastaMs = 0;
  static String _suprimirOverlayReservaLejanaViajeId = '';
  static final Set<String> _viajesClienteDescartadosSesion = <String>{};
  static final Map<String, Map<String, dynamic>> _bootstrapViajeCliente =
      <String, Map<String, dynamic>>{};

  /// Tras «Volver al inicio» desde reserva: `viajeActivoId` sigue en Firestore
  /// pero el shell no debe cubrir con [ViajeEnCursoCliente].
  static bool get suprimeOverlayReservaLejanaEnHome =>
      DateTime.now().millisecondsSinceEpoch <
          _suprimirOverlayReservaLejanaEnHomeHastaMs &&
      _suprimirOverlayReservaLejanaViajeId.isNotEmpty;

  static void _armarSupresionOverlayReservaLejanaEnHome(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _suprimirOverlayReservaLejanaViajeId = id;
    _suprimirOverlayReservaLejanaEnHomeHastaMs = DateTime.now()
        .add(const Duration(hours: 24))
        .millisecondsSinceEpoch;
    print(
      '[VIAJE_ACTIVO] supresión overlay reserva lejana en home id=$id',
    );
  }

  static bool viajeIdBloqueaOverlayPorReservaLejanaEnHome(String viajeId) {
    if (!suprimeOverlayReservaLejanaEnHome) return false;
    return viajeId.trim() == _suprimirOverlayReservaLejanaViajeId;
  }

  static void cancelarSupresionOverlayReservaLejanaEnHome([String? viajeId]) {
    final String id = (viajeId ?? '').trim();
    if (id.isNotEmpty &&
        _suprimirOverlayReservaLejanaViajeId.isNotEmpty &&
        id != _suprimirOverlayReservaLejanaViajeId) {
      final Map<String, dynamic>? peek = peekResumenViajeCliente(id);
      if (peek != null &&
          ViajePoolTaxistaGate.clienteDocIndicaConfirmacionReservaNoOverlay(
            peek,
          )) {
        return;
      }
      // Reserva suprimida en home, pero el cliente abrió viaje operativo (p. ej. Ahora).
      _suprimirOverlayReservaLejanaEnHomeHastaMs = 0;
      _suprimirOverlayReservaLejanaViajeId = '';
      return;
    }
    _suprimirOverlayReservaLejanaEnHomeHastaMs = 0;
    _suprimirOverlayReservaLejanaViajeId = '';
  }

  static Future<bool> _overlaySuprimidoParaReservaLejanaEnHome(
    String uid,
  ) async {
    if (!suprimeOverlayReservaLejanaEnHome) return false;
    try {
      final DocumentSnapshot<Map<String, dynamic>> uSnap =
          await _db.collection('usuarios').doc(uid).get();
      final String vid =
          (uSnap.data()?['viajeActivoId'] ?? '').toString().trim();
      if (vid.isEmpty) return false;
      if (vid != _suprimirOverlayReservaLejanaViajeId) return false;
      return true;
    } catch (_) {
      return suprimeOverlayReservaLejanaEnHome;
    }
  }

  static bool get flujoPostViajeClienteActivo =>
      _flujoPostViajeClienteViajeId.isNotEmpty;

  static String get flujoPostViajeClienteViajeId =>
      _flujoPostViajeClienteViajeId;

  static bool flujoPostViajeClienteBloquea(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return false;
    return _flujoPostViajeClienteViajeId == id;
  }

  static void marcarFlujoPostViajeCliente(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _flujoPostViajeClienteViajeId = id;
    forzarInicioClienteShell(duracion: kFlujoPostViajeClienteDuracion);
    cancelarMantenimientoOverlayViaje();
    notificarRebuildShell();
  }

  static void cerrarFlujoPostViajeCliente() {
    _flujoPostViajeClienteViajeId = '';
    cancelarForzarInicioClienteShellForzado();
    if (!debeMostrarBannerPausaCliente) {
      cancelarForzarInicioClienteShell();
    }
    notificarRebuildShell();
  }

  static void prepararSalidaClientePostViaje({required String viajeId}) {
    marcarFlujoPostViajeCliente(viajeId);
    _retomarClienteEnCurso = false;
  }

  static void registrarViajeOperativoCliente(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _viajeOperativoClienteConocido = id;
    try {
      final String? uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.trim().isNotEmpty) {
        unawaited(RaiLocalReadCache.rememberActiveTripId(uid, id));
      }
    } catch (_) {}
    if (_flujoPostViajeClienteViajeId.isNotEmpty &&
        _flujoPostViajeClienteViajeId != id) {
      _flujoPostViajeClienteViajeId = '';
      cancelarForzarInicioClienteShell();
    }
    if (_forzarInicioClienteShellForzadoViajeId.isNotEmpty &&
        _forzarInicioClienteShellForzadoViajeId != id) {
      cancelarForzarInicioClienteShellForzado();
    }
    notificarRebuildShell();
  }

  static String get viajeOperativoClienteConocido =>
      _viajeOperativoClienteConocido;

  static String get viajeIdPausaVoluntariaCliente =>
      _viajeIdPausaVoluntariaCliente;

  static String resolverViajeIdClienteParaPausa({String? preferido}) {
    final String p = (preferido ?? '').trim();
    if (p.isNotEmpty) return p;
    if (_viajeOperativoClienteConocido.isNotEmpty) {
      return _viajeOperativoClienteConocido;
    }
    return _viajeIdPausaVoluntariaCliente;
  }

  /// Post-viaje (factura/calificar): home sin reabrir overlay hasta terminar flujo.
  static bool get clientePostViajeEnHome =>
      debeForzarInicioClienteShell && flujoPostViajeClienteActivo;

  /// Banner de rescate: solo reserva programada lejana en home («Ver reserva»).
  /// Viaje operativo (multiparada, en curso, etc.) → overlay automático, sin «Retomar».
  static bool get debeMostrarBannerRecuperacionViaje {
    if (flujoPostViajeClienteActivo) return false;
    if (clienteSuprimirOverlayViajeActivo) return false;
    if (debeMantenerOverlayViajeEnShell) return false;
    if (retomarClienteEnCurso) return false;
    final String vid = resolverViajeIdClienteParaPausa();
    if (vid.isEmpty || viajeClienteDescartadoEnSesion(vid)) return false;
    final Map<String, dynamic>? peek = peekResumenViajeCliente(vid);
    String uidAuth = '';
    if (peek != null) {
      uidAuth =
          (peek['uidCliente'] ?? peek['clienteId'] ?? '').toString().trim();
    }
    if (uidAuth.isEmpty) {
      try {
        uidAuth = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
      } catch (_) {}
    }
    return peek != null &&
        ClienteModoViajePolicy.esReservaEspera(
          viajeDoc: peek,
          uidCliente: uidAuth,
        );
  }

  static void activarPausaVoluntariaClienteShell({String? viajeId}) {
    // Modelo viaje pegado: sin pausa en home (Mis viajes = rescate).
    print(
      '[VIAJE_ACTIVO] activarPausaVoluntaria omitido (viaje pegado) vid=${viajeId ?? ''}',
    );
  }

  /// Limpia pausa obsoleta en disco al arrancar (migración a viaje pegado).
  static Future<void> prepararModeloViajePegadoCliente(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) return;
    await limpiarPausaVoluntariaClientePersistida(u);
    if (!flujoPostViajeClienteActivo) {
      cancelarForzarInicioClienteShell();
      _viajeIdPausaVoluntariaCliente = '';
    }
  }

  /// Cold start: si el cliente pausó con atrás, quedarse en home + banner (sin overlay).
  static Future<void> restaurarPausaVoluntariaClienteSiAplica(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) return;
    final String paused =
        (await RaiLocalReadCache.lastKnownClientePausaVoluntaria(u) ?? '')
            .trim();
    if (paused.isEmpty) return;
    if (viajeClienteDescartadoEnSesion(paused)) {
      await RaiLocalReadCache.clearClientePausaVoluntaria(u);
      return;
    }
    if (await ViajesRepo.viajeDocAusenteOInaccesibleParaCliente(paused)) {
      await RaiLocalReadCache.clearClientePausaVoluntaria(u);
      return;
    }
    _viajeIdPausaVoluntariaCliente = paused;
    _viajeOperativoClienteConocido = paused;
    forzarInicioClienteShell(duracion: const Duration(hours: 24));
    _bannerPausaGraciaHastaMs =
        DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch;
    cancelarMantenimientoOverlayViaje();
    print(
      '[VIAJE_ACTIVO] pausa voluntaria restaurada desde disco vid=$paused',
    );
  }

  static Future<bool> clienteDebePermanecerEnHomePorPausa(
    String uid,
    String viajeId,
  ) async {
    final String u = uid.trim();
    final String id = viajeId.trim();
    if (u.isEmpty || id.isEmpty) return false;
    if (debeForzarInicioClienteShell && !flujoPostViajeClienteActivo) {
      return true;
    }
    final String paused =
        (await RaiLocalReadCache.lastKnownClientePausaVoluntaria(u) ?? '')
            .trim();
    if (paused.isEmpty || paused != id) return false;
    activarPausaVoluntariaClienteShell(viajeId: id);
    return true;
  }

  static Future<void> limpiarPausaVoluntariaClientePersistida([String? uid]) async {
    final String u =
        (uid ?? FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    if (u.isEmpty) return;
    await RaiLocalReadCache.clearClientePausaVoluntaria(u);
  }

  static bool get debeMostrarBannerPausaCliente =>
      !flujoPostViajeClienteActivo &&
      (_viajeIdPausaVoluntariaCliente.isNotEmpty ||
          _viajeOperativoClienteConocido.isNotEmpty ||
          debeForzarInicioClienteShell);

  /// Sembrar id para banner «Retomar» tras cold start sin overlay.
  /// Reserva lejana en home: sin banner «Retomar», sin bloqueo de overlay.
  static void liberarReservaProgramadaLejanaEnHome({
    String? viajeId,
    Map<String, dynamic>? docHint,
    bool salidaReservaExplicita = false,
  }) {
    final String id = (viajeId ?? '').trim();
    Map<String, dynamic>? d = docHint;
    if (d == null && id.isNotEmpty) {
      d = peekResumenViajeCliente(id);
    }
    String uidAuth = '';
    if (d != null) {
      uidAuth = (d['uidCliente'] ?? d['clienteId'] ?? '').toString().trim();
    }
    if (uidAuth.isEmpty) {
      try {
        uidAuth = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
      } catch (_) {}
    }
    bool esLejana = d != null &&
        ClienteModoViajePolicy.esReservaEspera(
          viajeDoc: d,
          uidCliente: uidAuth,
        );
    if (salidaReservaExplicita &&
        id.isNotEmpty &&
        !esLejana &&
        d != null &&
        d['programado'] == true &&
        d['esAhora'] != true) {
      esLejana = true;
    }
    if (!esLejana && !salidaReservaExplicita) {
      if (clienteBlindajeEntradaViajeEnCurso) {
        final String op = _viajeOperativoClienteConocido.trim();
        if (op.isNotEmpty && (id.isEmpty || id == op)) {
          print(
            '[VIAJE_ACTIVO] liberarReservaProgramada omitido (blindaje entrada) id=$id',
          );
          return;
        }
      }
      return;
    }
    if (clienteBlindajeEntradaViajeEnCurso) {
      cerrarBlindajeEntradaViajeEnCurso();
    }
    _retomarClienteEnCurso = false;
    cancelarForzarInicioClienteShell();
    cancelarMantenimientoOverlayViaje();
    if (id.isNotEmpty) {
      if (_viajeOperativoClienteConocido == id) {
        _viajeOperativoClienteConocido = '';
      }
      if (_viajeIdPausaVoluntariaCliente == id) {
        _viajeIdPausaVoluntariaCliente = '';
      }
      final String st = d != null
          ? EstadosViaje.normalizar((d['estado'] ?? '').toString())
          : '';
      final bool esCancelado =
          d != null && EstadosViaje.esCancelado(st);
      if (d != null && d.isNotEmpty && !esCancelado) {
        sembrarBootstrapViajeCliente(id, d);
      }
      if (esCancelado) {
        _bootstrapViajeCliente.remove(id);
        cancelarSupresionOverlayReservaLejanaEnHome(id);
      } else if (esLejana || salidaReservaExplicita) {
        _armarSupresionOverlayReservaLejanaEnHome(id);
      }
    }
    ClienteShellNavBridge.ocultarViajeEnCursoEnShell();
    _bannerPausaGraciaHastaMs = 0;
    notificarRebuildShell();
  }

  /// Viaje operativo: overlay pegado. Nunca banner «Retomar» en home.
  static void prepararOverlayViajeOperativoCliente(
    String viajeId, {
    Map<String, dynamic>? docHint,
  }) {
    final String id = viajeId.trim();
    if (id.isEmpty || flujoPostViajeClienteBloquea(id)) return;
    final Map<String, dynamic>? d = docHint ?? peekResumenViajeCliente(id);
    if (d != null) {
      final String uidAuth =
          (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
      final bool soloReservaEnHome = ClienteModoViajePolicy.esReservaEspera(
        viajeDoc: d,
        uidCliente: uidAuth,
      );
      if (soloReservaEnHome) {
        liberarReservaProgramadaLejanaEnHome(
          viajeId: id,
          docHint: d,
          salidaReservaExplicita: true,
        );
        return;
      }
    }
    cancelarSupresionOverlayReservaLejanaEnHome(id);
    registrarViajeOperativoCliente(id);
    cancelarForzarInicioClienteShell();
    _viajeIdPausaVoluntariaCliente = '';
    mantenerOverlayViajeEnShell(const Duration(minutes: 30));
    final String uidAuth =
        (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    if (uidAuth.isNotEmpty) {
      unawaited(RaiLocalReadCache.rememberActiveTripId(uidAuth, id));
    }
    if (d != null && d.isNotEmpty) {
      sembrarBootstrapViajeCliente(id, d);
    }
    _bannerPausaGraciaHastaMs = 0;
    notificarRebuildShell();
  }

  static void sembrarViajeClienteParaRetomarEnHome(
    String viajeId, {
    Map<String, dynamic>? docHint,
  }) {
    prepararOverlayViajeOperativoCliente(viajeId, docHint: docHint);
  }

  /// Resuelve viaje activo del cliente (query + caché) y prepara overlay o retomar.
  static Future<String?> hidratarViajeActivoCliente(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) return null;
    reconciliarUidSesionOperativa(u);
    try {
      final DocumentSnapshot<Map<String, dynamic>>? doc =
          await obtenerDocumentoViajeActivo(u);
      if (doc == null || !doc.exists) {
        final String cached =
            (await RaiLocalReadCache.lastKnownActiveTripId(u) ?? '').trim();
        if (cached.isNotEmpty &&
            !viajeClienteDescartadoEnSesion(cached) &&
            !flujoPostViajeClienteBloquea(cached)) {
          final Map<String, dynamic>? peek =
              peekResumenViajeCliente(cached);
          if (peek != null &&
              ClienteModoViajePolicy.esReservaEspera(
                viajeDoc: peek,
                uidCliente: u,
              )) {
            liberarReservaProgramadaLejanaEnHome(viajeId: cached);
            return cached;
          }
          prepararOverlayViajeOperativoCliente(cached, docHint: peek);
          return cached;
        }
        return null;
      }
      final Map<String, dynamic> d = doc.data() ?? <String, dynamic>{};
      if (!viajeDocCuentaComoSeguimientoParaUsuario(d, u)) return null;
      if (ClienteModoViajePolicy.esReservaEspera(viajeDoc: d, uidCliente: u)) {
        sembrarBootstrapViajeCliente(doc.id, d);
        unawaited(RaiLocalReadCache.rememberActiveTripId(u, doc.id));
        liberarReservaProgramadaLejanaEnHome(viajeId: doc.id);
        return doc.id;
      }
      registrarViajeOperativoCliente(doc.id);
      unawaited(RaiLocalReadCache.rememberActiveTripId(u, doc.id));
      sembrarBootstrapViajeCliente(doc.id, d);
      return doc.id;
    } catch (e) {
      print('[VIAJE_ACTIVO] hidratarViajeActivoCliente error: $e');
      return null;
    }
  }

  static bool get enGraciaBannerPausaCliente =>
      DateTime.now().millisecondsSinceEpoch < _bannerPausaGraciaHastaMs;

  static bool viajeClienteDescartadoEnSesion(String viajeId) =>
      _viajesClienteDescartadosSesion.contains(viajeId.trim());

  static void markClienteTripScreenMounted() {
    if (suprimeOverlayReservaLejanaEnHome) {
      print(
        '[VIAJE_ACTIVO] markClienteTripScreenMounted ignorado (reserva lejana en home)',
      );
      cancelarMantenimientoOverlayViaje();
      ClienteShellNavBridge.ocultarViajeEnCursoEnShell();
      notificarRebuildShell();
      return;
    }
    final String conocido = _viajeOperativoClienteConocido.trim();
    if (conocido.isNotEmpty) {
      final Map<String, dynamic>? peek =
          peekResumenViajeCliente(conocido);
      String uidBanner = '';
      if (peek != null) {
        uidBanner =
            (peek['uidCliente'] ?? peek['clienteId'] ?? '').toString().trim();
      }
      if (peek != null &&
          ClienteModoViajePolicy.esReservaEspera(
            viajeDoc: peek,
            uidCliente: uidBanner,
          )) {
        liberarReservaProgramadaLejanaEnHome(
          viajeId: conocido,
          docHint: peek,
          salidaReservaExplicita: true,
        );
        return;
      }
    }
    _retomarClienteEnCurso = true;
    _retomarClienteGeneracion++;
    cerrarBlindajeEntradaViajeEnCurso();
    unawaited(limpiarPausaVoluntariaClientePersistida());
    if (!flujoPostViajeClienteActivo) {
      cancelarForzarInicioClienteShell();
      mantenerOverlayViajeEnShell(const Duration(minutes: 30));
    }
    notificarRebuildShell();
  }

  static void markClienteTripScreenUnmounted() {
    if (clienteBlindajeEntradaViajeEnCurso) {
      print(
        '[VIAJE_ACTIVO] markClienteTripScreenUnmounted ignorado (blindaje entrada)',
      );
      return;
    }
    _retomarClienteEnCurso = false;
  }

  static bool get retomarClienteEnCurso => _retomarClienteEnCurso;

  static int get retomarClienteGeneracion => _retomarClienteGeneracion;

  static String _viajeOperativoTaxistaConocido = '';
  static bool _retomarTaxistaEnCurso = false;

  static String get viajeOperativoTaxistaConocido =>
      _viajeOperativoTaxistaConocido;

  static bool get retomarTaxistaEnCurso => _retomarTaxistaEnCurso;

  static void registrarViajeOperativoTaxista(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _viajeOperativoTaxistaConocido = id;
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.trim().isNotEmpty) {
      unawaited(RaiLocalReadCache.rememberActiveTripId(uid, id));
    }
    notificarRebuildShell();
  }

  static void markTaxistaTripScreenMounted() {
    _retomarTaxistaEnCurso = true;
    bloquearShellTaxistaTrasAceptar(const Duration(minutes: 30));
    notificarRebuildShell();
  }

  static void markTaxistaTripScreenUnmounted() {
    _retomarTaxistaEnCurso = false;
  }

  /// Tras factura/post-viaje: limpia overlay, bloqueo y caché antes de volver al pool.
  /// Evita quedar en «Cargando tu viaje…» con un viaje ya completado (turismo/pool).
  static Future<void> prepararSalidaTaxistaAlInicio({
    String? viajeIdCompletado,
  }) async {
    final String vid = (viajeIdCompletado ?? '').trim();
    markTaxistaTripScreenUnmounted();
    cancelarBloqueoShellTaxista();
    cancelarMantenimientoOverlayViaje();
    if (vid.isNotEmpty && _viajeOperativoTaxistaConocido == vid) {
      _viajeOperativoTaxistaConocido = '';
    } else if (vid.isEmpty) {
      _viajeOperativoTaxistaConocido = '';
    }
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.trim().isNotEmpty) {
      final String u = uid.trim();
      await ViajesRepo.limpiarViajeActivoSiNoOperativo(u);
      await RaiLocalReadCache.clearActiveTripId(u);
    }
    notificarRebuildShell();
    print(
      '[VIAJE_ACTIVO] prepararSalidaTaxistaAlInicio vid=${vid.isEmpty ? "—" : vid}',
    );
  }

  static Future<bool> viajeDocSigueOperativoParaTaxista(
    String viajeId,
    String uid,
  ) async {
    final String id = viajeId.trim();
    final String u = uid.trim();
    if (id.isEmpty || u.isEmpty) return false;
    try {
      final DocumentSnapshot<Map<String, dynamic>> vSnap =
          await _db.collection('viajes').doc(id).get();
      if (!vSnap.exists) return false;
      return ViajesRepo.viajeVisibleEnCursoTaxista(
        vSnap.data() ?? <String, dynamic>{},
        u,
      );
    } catch (e) {
      print('[VIAJE_ACTIVO] viajeDocSigueOperativoParaTaxista error: $e');
      return false;
    }
  }

  static bool pausaClienteBloqueadaPorRetomar({int? generacionInicio}) {
    if (!_retomarClienteEnCurso) return false;
    if (generacionInicio == null) return true;
    return generacionInicio != _retomarClienteGeneracion;
  }

  static void cancelarForzarInicioClienteShellForzado() {
    _forzarInicioClienteShellForzadoViajeId = '';
    if (!flujoPostViajeClienteActivo && !debeMostrarBannerPausaCliente) {
      cancelarForzarInicioClienteShell();
    }
    notificarRebuildShell();
  }

  static Future<bool> viajeDocSigueOperativoParaCliente(
    String viajeId,
    String uid,
  ) async {
    final String id = viajeId.trim();
    final String u = uid.trim();
    if (id.isEmpty || u.isEmpty) return false;
    if (viajeClienteDescartadoEnSesion(id)) return false;
    try {
      final DocumentSnapshot<Map<String, dynamic>> vSnap =
          await _db.collection('viajes').doc(id).get();
      if (!vSnap.exists) return false;
      final Map<String, dynamic> d = vSnap.data() ?? <String, dynamic>{};
      final bool esCliente = (d['uidCliente'] ?? '').toString().trim() == u ||
          (d['clienteId'] ?? '').toString().trim() == u;
      if (!esCliente) return false;
      final String st =
          EstadosViaje.normalizar((d['estado'] ?? '').toString());
      if (d['completado'] == true || EstadosViaje.esTerminal(st)) {
        return false;
      }
      return ViajePoolTaxistaGate.viajeDocDebeMostrarOverlayShell(d, u);
    } catch (e) {
      print('[VIAJE_ACTIVO] viajeDocSigueOperativoParaCliente error: $e');
      if (_esFirestorePermisoDenegado(e)) {
        final bool ausente =
            await ViajesRepo.viajeDocAusenteOInaccesibleParaCliente(id);
        print(
          '[VIAJE_ACTIVO] viajeDocSigueOperativoParaCliente → ${!ausente} '
          '(permission-denied, ausente=$ausente)',
        );
        return !ausente;
      }
      try {
        final DocumentSnapshot<Map<String, dynamic>>? doc =
            await ViajesRepo.getViajeActivoParaUsuario(u);
        if (doc != null && doc.id == id) {
          print(
            '[VIAJE_ACTIVO] viajeDocSigueOperativoParaCliente → true (query fallback)',
          );
          return true;
        }
      } catch (_) {}
      final String cached =
          (await RaiLocalReadCache.lastKnownActiveTripId(u) ?? '').trim();
      if (cached == id) {
        print(
          '[VIAJE_ACTIVO] viajeDocSigueOperativoParaCliente → true (caché local)',
        );
        return true;
      }
      return false;
    }
  }

  static Future<String?> repararViajeActivoClienteSiHuerfano(
    String uid, {
    String? viajeIdHint,
  }) async {
    final String u = uid.trim();
    if (u.isEmpty) return null;
    final String hint = (viajeIdHint ?? '').trim();
    if (hint.isEmpty) return null;
    if (viajeClienteDescartadoEnSesion(hint)) return null;
    if (await ViajesRepo.viajeDocAusenteOInaccesibleParaCliente(hint)) {
      return null;
    }
    if (!await viajeDocSigueOperativoParaCliente(hint, u)) return null;
    try {
      final DocumentSnapshot<Map<String, dynamic>> userSnap =
          await _db.collection('usuarios').doc(u).get();
      final String activo =
          (userSnap.data()?['viajeActivoId'] ?? '').toString().trim();
      if (activo != hint) {
        await _db.collection('usuarios').doc(u).set({
          'viajeActivoId': hint,
          'updatedAt': FieldValue.serverTimestamp(),
          'actualizadoEn': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      registrarViajeOperativoCliente(hint);
      return hint;
    } catch (e) {
      print('[VIAJE_ACTIVO] repararViajeActivoClienteSiHuerfano error: $e');
      return null;
    }
  }

  /// No mostrar «Ya tienes un viaje activo» si el overlay del viaje recién
  /// confirmado ya está armado (doble tap / carrera create+retomar).
  static bool clienteDebeOmitirSnackViajeActivoDuplicado() {
    return clienteCreandoViaje ||
        clienteBlindajeEntradaViajeEnCurso ||
        retomarClienteEnCurso ||
        debeMantenerOverlayViajeEnShell ||
        viajeOperativoClienteConocido.isNotEmpty;
  }

  static DateTime? _clienteChequeoDuplicadoPedidoOkAt;

  /// Tras [clienteViajeActivoImpideNuevoPedido] OK: evita re-query masiva al persistir.
  static void registrarChequeoDuplicadoPedidoReciente() {
    _clienteChequeoDuplicadoPedidoOkAt = DateTime.now();
  }

  static bool get puedeOmitirQueryDuplicadoAlCrearViaje {
    final DateTime? t = _clienteChequeoDuplicadoPedidoOkAt;
    if (t == null) return false;
    return DateTime.now().difference(t) < const Duration(minutes: 3);
  }

  /// Quita blindaje/overlay si la sesión ya no corresponde a un viaje en ruta.
  static void limpiarBanderasSesionViajeCliente() {
    cerrarBlindajeEntradaViajeEnCurso();
    _retomarClienteEnCurso = false;
    restablecerClienteCreandoViaje();
    cancelarMantenimientoOverlayViaje(forzar: true);
    cancelarForzarInicioClienteShell();
    _viajeOperativoClienteConocido = '';
    ClienteShellNavBridge.ocultarViajeEnCursoEnShell();
    notificarRebuildShell();
    print('[VIAJE_ACTIVO] limpiarBanderasSesionViajeCliente');
  }

  /// UID al que corresponde el estado operativo en RAM (overlay, bootstrap, etc.).
  static String _uidEstadoOperativoEnRam = '';

  /// Tras cerrar sesión o cambiar de cuenta: no dejar viaje de A en el shell de B.
  static void limpiarEstadoOperativoEnMemoriaAlCambiarCuenta() {
    limpiarBanderasSesionViajeCliente();
    markTaxistaTripScreenUnmounted();
    cancelarBloqueoShellTaxista();
    liberarBloqueoCobroEfectivoTaxista();
    _viajeOperativoTaxistaConocido = '';
    _flujoPostViajeClienteViajeId = '';
    _viajeIdPausaVoluntariaCliente = '';
    _forzarInicioClienteShellForzadoViajeId = '';
    cancelarForzarInicioClienteShell();
    cancelarForzarInicioClienteShellForzado();
    _bootstrapViajeCliente.clear();
    _suprimirOverlayReservaLejanaEnHomeHastaMs = 0;
    _suprimirOverlayReservaLejanaViajeId = '';
    _bannerPausaGraciaHastaMs = 0;
    _viajesClienteDescartadosSesion.clear();
    _uidEstadoOperativoEnRam = '';
    ClienteShellNavBridge.ocultarViajeEnCursoEnShell();
    notificarRebuildShell();
    print('[VIAJE_ACTIVO] limpiarEstadoOperativoEnMemoriaAlCambiarCuenta');
  }

  /// Si Firebase Auth cambió de uid sin pasar por null, limpia RAM del usuario anterior.
  static void reconciliarUidSesionOperativa(String uid) {
    final String u = uid.trim();
    if (u.isEmpty) {
      limpiarEstadoOperativoEnMemoriaAlCambiarCuenta();
      return;
    }
    if (_uidEstadoOperativoEnRam.isNotEmpty &&
        _uidEstadoOperativoEnRam != u) {
      print(
        '[VIAJE_ACTIVO] reconciliarUidSesionOperativa '
        '${_uidEstadoOperativoEnRam} → $u',
      );
      limpiarEstadoOperativoEnMemoriaAlCambiarCuenta();
    }
    _uidEstadoOperativoEnRam = u;
  }

  static bool _viajeOperativoEnRamPerteneceAUid(String uid) {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    final String op = _viajeOperativoClienteConocido.trim();
    if (op.isEmpty) return true;
    final Map<String, dynamic>? peek = peekResumenViajeCliente(op);
    if (peek != null && peek.isNotEmpty) {
      return _usuarioParticipaViajeDoc(peek, u);
    }
    return false;
  }

  /// Firestore primero: si no hay viaje operativo, no dejar RAM bloqueando Ahora.
  static Future<void> coherentizarSesionClienteConFirestoreParaNuevoViaje(
    String uid,
  ) async {
    final String u = uid.trim();
    if (u.isEmpty) return;
    final bool impide = await clienteViajeActivoImpideNuevoPedido(
      u,
      nuevoEsAhora: true,
      soloEnlaceRapido: true,
    );
    if (!impide) {
      limpiarBanderasSesionViajeCliente();
    }
  }

  /// Si `viajeActivoId` es reserva/cola (no taxi en ruta), quita blindaje y overlay.
  static Future<void> liberarSesionClienteSiViajeEnColaReserva(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) return;

    Future<Map<String, dynamic>?> leerDoc(String id) async {
      final String vid = id.trim();
      if (vid.isEmpty) return null;
      try {
        final DocumentSnapshot<Map<String, dynamic>> vSnap =
            await _db.collection('viajes').doc(vid).get();
        if (vSnap.exists) return vSnap.data();
      } catch (e) {
        print('[VIAJE_ACTIVO] liberarSesionSiColaReserva doc/$vid: $e');
      }
      return peekResumenViajeCliente(vid);
    }

    String viajeActivo = '';
    String siguiente = '';
    try {
      final DocumentSnapshot<Map<String, dynamic>> userSnap =
          await _db.collection('usuarios').doc(u).get();
      final Map<String, dynamic>? ud = userSnap.data();
      viajeActivo = (ud?['viajeActivoId'] ?? '').toString().trim();
      siguiente = (ud?['siguienteViajeId'] ?? '').toString().trim();
    } catch (e) {
      print('[VIAJE_ACTIVO] liberarSesionSiColaReserva usuario: $e');
      viajeActivo = _viajeOperativoClienteConocido.trim();
      if (viajeActivo.isEmpty) {
        try {
          viajeActivo =
              (await RaiLocalReadCache.lastKnownActiveTripId(u) ?? '').trim();
        } catch (_) {}
      }
    }

    Map<String, dynamic>? dActivo = await leerDoc(viajeActivo);
    if (dActivo != null &&
        ViajePoolTaxistaGate.colaClienteNoCompiteConPedidoAhora(dActivo, u)) {
      _limpiarFlagsSesionParaNuevoPedidoConReservaParalela(
        uid: u,
        viajeId: viajeActivo,
        doc: dActivo,
      );
      return;
    }

    if (dActivo == null &&
        viajeActivo.isEmpty &&
        siguiente.isNotEmpty) {
      final Map<String, dynamic>? dSig = await leerDoc(siguiente);
      if (dSig != null &&
          ViajePoolTaxistaGate.colaClienteNoCompiteConPedidoAhora(dSig, u)) {
        _limpiarFlagsSesionParaNuevoPedidoConReservaParalela(
          uid: u,
          viajeId: siguiente,
          doc: dSig,
        );
      }
    }
  }

  static void _limpiarFlagsSesionParaNuevoPedidoConReservaParalela({
    required String uid,
    required String viajeId,
    required Map<String, dynamic> doc,
  }) {
    cerrarBlindajeEntradaViajeEnCurso();
    _retomarClienteEnCurso = false;
    restablecerClienteCreandoViaje();
    cancelarMantenimientoOverlayViaje(forzar: true);
    cancelarForzarInicioClienteShell();
    _viajeOperativoClienteConocido = '';
    liberarReservaProgramadaLejanaEnHome(
      viajeId: viajeId,
      docHint: doc,
      salidaReservaExplicita: true,
    );
    ClienteShellNavBridge.ocultarViajeEnCursoEnShell();
    notificarRebuildShell();
    print(
      '[VIAJE_ACTIVO] sesión liberada — reserva/cola id=$viajeId uid=$uid',
    );
  }

  /// `true` si blindaje/overlay impiden abrir Programar (no cuenta reserva/cola).
  static Future<bool> sesionClienteBloqueaFlujoNuevoViaje(String uid) async {
    if (clienteCreandoViaje) return true;

    final bool tieneBanderasSesion =
        clienteBlindajeEntradaViajeEnCurso ||
        retomarClienteEnCurso ||
        debeMantenerOverlayViajeEnShell ||
        viajeOperativoClienteConocido.trim().isNotEmpty;

    if (!tieneBanderasSesion) return false;

    final String u = uid.trim();
    Map<String, dynamic>? d;
    String viajeId = viajeOperativoClienteConocido.trim();
    try {
      if (viajeId.isNotEmpty) {
        final DocumentSnapshot<Map<String, dynamic>> vSnap =
            await _db.collection('viajes').doc(viajeId).get();
        if (vSnap.exists) d = vSnap.data();
      }
      if (d == null) {
        final DocumentSnapshot<Map<String, dynamic>> userSnap =
            await _db.collection('usuarios').doc(u).get();
        viajeId =
            (userSnap.data()?['viajeActivoId'] ?? '').toString().trim();
        if (viajeId.isNotEmpty) {
          final DocumentSnapshot<Map<String, dynamic>> vSnap =
              await _db.collection('viajes').doc(viajeId).get();
          if (vSnap.exists) d = vSnap.data();
        }
      }
    } catch (e) {
      print('[VIAJE_ACTIVO] sesionClienteBloqueaFlujo: $e');
    }

    if (d != null &&
        d.isNotEmpty &&
        ViajePoolTaxistaGate.colaClienteNoCompiteConPedidoAhora(d, u)) {
      _limpiarFlagsSesionParaNuevoPedidoConReservaParalela(
        uid: u,
        viajeId: viajeId.isNotEmpty ? viajeId : '',
        doc: d,
      );
      return false;
    }

    final bool impideRapido = await clienteViajeActivoImpideNuevoPedido(
      u,
      nuevoEsAhora: true,
      soloEnlaceRapido: true,
    );
    if (!impideRapido) {
      limpiarBanderasSesionViajeCliente();
      return false;
    }

    if (d == null) {
      limpiarBanderasSesionViajeCliente();
      return false;
    }

    if (clienteBlindajeEntradaViajeEnCurso ||
        retomarClienteEnCurso) {
      return true;
    }
    final String conocido = viajeOperativoClienteConocido.trim();
    if (debeMantenerOverlayViajeEnShell &&
        conocido.isNotEmpty &&
        !viajeClienteDescartadoEnSesion(conocido)) {
      return true;
    }
    return false;
  }

  /// Antes de abrir Programar / Pedir ahora: quita overlay y banderas obsoletas
  /// si Firestore ya no tiene viaje que bloquee un pedido nuevo.
  static bool _viajeDocEsBolaOperativaEnCurso(Map<String, dynamic> data) {
    if (!ViajePoolTaxistaGate.esViajeEspejoBolaParaFlujo(data)) return false;
    return !ViajePoolTaxistaGate.debeUsarFlujoBolaPuebloEnLugarDeViajeEnCurso(
      data,
    );
  }

  static Future<void> reconciliarSesionClienteAntesDeNuevoPedido(
    String uid,
  ) async {
    final String u = uid.trim();
    if (u.isEmpty) return;

    DocumentSnapshot<Map<String, dynamic>>? bloqueoRapido;
    try {
      bloqueoRapido =
          await ViajesRepo.viajeOperativoClienteBloqueoRapidoPorEnlace(
        uidCliente: u,
        nuevoEsAhora: true,
      );
    } catch (e) {
      print('[VIAJE_ACTIVO] reconciliarSesionCliente enlace: $e');
    }
    if (bloqueoRapido != null) {
      final Map<String, dynamic> dEnlace =
          bloqueoRapido.data() ?? <String, dynamic>{};
      if (_viajeDocEsBolaOperativaEnCurso(dEnlace)) {
        print(
          '[VIAJE_ACTIVO] reconciliarSesionCliente omitido (bola en curso)',
        );
        return;
      }
      if (ViajePoolTaxistaGate.viajeEnFirestoreBloqueaPedidoInstantaneo(
        dEnlace,
        u,
      )) {
        return;
      }
    }

    final String op = _viajeOperativoClienteConocido.trim();
    final bool opDescartado =
        op.isEmpty || viajeClienteDescartadoEnSesion(op);

    if (!opDescartado) {
      try {
        Map<String, dynamic>? d = peekResumenViajeCliente(op);
        if (d == null) {
          final DocumentSnapshot<Map<String, dynamic>> snap =
              await _db.collection('viajes').doc(op).get();
          if (snap.exists) d = snap.data();
        }
        if (d != null) {
          if (_viajeDocEsBolaOperativaEnCurso(d)) {
            print(
              '[VIAJE_ACTIVO] reconciliarSesionCliente omitido (bola peek)',
            );
            return;
          }
          if (ViajePoolTaxistaGate.viajeEnFirestoreBloqueaPedidoInstantaneo(
            d,
            u,
          )) {
            return;
          }
        }
      } catch (e) {
        print('[VIAJE_ACTIVO] reconciliarSesionCliente peek/$op: $e');
      }
    }

    cerrarBlindajeEntradaViajeEnCurso();
    _retomarClienteEnCurso = false;
    cancelarMantenimientoOverlayViaje(forzar: true);
    if (op.isNotEmpty && !viajeClienteDescartadoEnSesion(op)) {
      final Map<String, dynamic>? peekReserva = peekResumenViajeCliente(op);
      if (peekReserva != null &&
          ViajePoolTaxistaGate.reservaProgramadaNoBloqueaViajeAhora(
            peekReserva,
            u,
          )) {
        liberarReservaProgramadaLejanaEnHome(
          viajeId: op,
          docHint: peekReserva,
          salidaReservaExplicita: true,
        );
      }
    }
    _viajeOperativoClienteConocido = '';
    if (debeForzarInicioClienteShell) {
      cancelarForzarInicioClienteShell();
    }
    ClienteShellNavBridge.ocultarViajeEnCursoEnShell();
    notificarRebuildShell();
    print(
      '[VIAJE_ACTIVO] reconciliarSesionCliente → listo para nuevo pedido',
    );
  }

  static Future<bool> clienteViajeActivoImpideNuevoPedido(
    String uid, {
    bool nuevoEsAhora = true,
    /// En confirmar: enlace `viajeActivoId` + sesión; la transacción de crear
    /// ya hace query completa si hace falta (evita 1–3s antes del spinner).
    bool soloEnlaceRapido = false,
  }) async {
    final String u = uid.trim();
    if (u.isEmpty) return false;

    final String conocido = viajeOperativoClienteConocido.trim();
    if (conocido.isNotEmpty &&
        !viajeClienteDescartadoEnSesion(conocido) &&
        !flujoPostViajeClienteBloquea(conocido)) {
      final Map<String, dynamic>? peek = peekResumenViajeCliente(conocido);
      Map<String, dynamic>? datosBloqueo = peek;
      if (datosBloqueo == null) {
        if (debeMantenerOverlayViajeEnShell ||
            retomarClienteEnCurso ||
            clienteBlindajeEntradaViajeEnCurso) {
          return true;
        }
        try {
          final DocumentSnapshot<Map<String, dynamic>> snap =
              await _db.collection('viajes').doc(conocido).get();
          if (!snap.exists) {
            _viajeOperativoClienteConocido = '';
            return false;
          }
          datosBloqueo = snap.data();
        } catch (e) {
          print(
            '[VIAJE_ACTIVO] clienteViajeActivoImpideNuevoPedido peek/$conocido: $e',
          );
          if (viajeClienteDescartadoEnSesion(conocido)) return false;
          if (await ViajesRepo.viajeQueryMatchEsFantasmaParaCliente(conocido)) {
            _viajeOperativoClienteConocido = '';
            return false;
          }
          return false;
        }
      }
      if (datosBloqueo != null &&
          ViajePoolTaxistaGate.clienteViajeExistenteBloqueaNuevoPedido(
            datosBloqueo,
            u,
            nuevoEsAhora: nuevoEsAhora,
          )) {
        return true;
      }
      _viajeOperativoClienteConocido = '';
    }

    try {
      final DocumentSnapshot<Map<String, dynamic>>? doc =
          await ViajesRepo.viajeOperativoClienteBloqueoRapidoPorEnlace(
        uidCliente: u,
        nuevoEsAhora: nuevoEsAhora,
      );
      if (doc != null) return true;
      if (soloEnlaceRapido) {
        registrarChequeoDuplicadoPedidoReciente();
        return false;
      }

      final DocumentSnapshot<Map<String, dynamic>>? porQuery =
          await ViajesRepo.viajeOperativoClienteQueBloqueaNuevoPedido(
        uidCliente: u,
        nuevoEsAhora: nuevoEsAhora,
      );
      if (porQuery == null) {
        registrarChequeoDuplicadoPedidoReciente();
        return false;
      }
      return true;
    } catch (e) {
      print('[VIAJE_ACTIVO] clienteViajeActivoImpideNuevoPedido error: $e');
      return false;
    }
  }

  /// Tras cambiar de cuenta / cold start: muestra viaje en curso con caché local
  /// mientras Firestore termina de cargar (un solo teléfono cliente ↔ taxista).
  static Future<bool> intentarOverlayClienteDesdeCacheLocal(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    reconciliarUidSesionOperativa(u);
    if (flujoPostViajeClienteActivo) return false;
    if (debeMantenerOverlayViajeEnShell &&
        viajeOperativoClienteConocido.isNotEmpty) {
      if (!_viajeOperativoEnRamPerteneceAUid(u)) {
        limpiarBanderasSesionViajeCliente();
        return false;
      }
      return true;
    }
    final String cached =
        (await RaiLocalReadCache.lastKnownActiveTripId(u) ?? '').trim();
    if (cached.isEmpty || viajeClienteDescartadoEnSesion(cached)) return false;
    if (flujoPostViajeClienteBloquea(cached)) return false;
    if (viajeIdBloqueaOverlayPorReservaLejanaEnHome(cached)) return false;
    final Map<String, dynamic>? peek = peekResumenViajeCliente(cached);
    if (peek != null &&
        ClienteModoViajePolicy.esReservaEspera(
          viajeDoc: peek,
          uidCliente: u,
        )) {
      return false;
    }
    try {
      final DocumentSnapshot<Map<String, dynamic>> vSnap =
          await _db.collection('viajes').doc(cached).get();
      if (vSnap.exists) {
        final Map<String, dynamic> d = vSnap.data() ?? <String, dynamic>{};
        if (!_usuarioParticipaViajeDoc(d, u) ||
            !viajeDocCuentaComoSeguimientoParaUsuario(d, u)) {
          unawaited(RaiLocalReadCache.clearActiveTripId(u));
          return false;
        }
        if (ClienteModoViajePolicy.esReservaEspera(
          viajeDoc: d,
          uidCliente: u,
        )) {
          sembrarBootstrapViajeCliente(cached, d);
          liberarReservaProgramadaLejanaEnHome(
            viajeId: cached,
            docHint: d,
          );
          return false;
        }
      }
    } catch (_) {}
    registrarViajeOperativoCliente(cached);
    mantenerOverlayViajeEnShell(const Duration(minutes: 5));
    notificarRebuildShell();
    print('[VIAJE_ACTIVO] overlay optimista desde caché local id=$cached');
    return true;
  }

  /// Si ya hay viaje operativo: repara `viajeActivoId` y abre viaje en curso (Uber-style).
  static Future<void> retomarViajeOperativoClienteTrasBloqueoCreacion(
    String uid, {
    bool nuevoEsAhora = true,
  }) async {
    final String u = uid.trim();
    if (u.isEmpty) return;
    try {
      final DocumentSnapshot<Map<String, dynamic>>? doc =
          await ViajesRepo.viajeOperativoClienteQueBloqueaNuevoPedido(
        uidCliente: u,
        nuevoEsAhora: nuevoEsAhora,
      );
      if (doc == null || !doc.exists) return;
      await repararViajeActivoClienteSiHuerfano(u, viajeIdHint: doc.id);
      NavigationService.retomarViajeActivoCliente();
    } catch (e) {
      print('[VIAJE_ACTIVO] retomarViajeOperativoClienteTrasBloqueoCreacion: $e');
    }
  }

  /// Viaje borrado en consola / `viajeActivoId` huérfano: limpia pausa, banner y caché.
  static Future<void> liberarClienteTrasViajeEliminado(
    String viajeId, {
    String? uid,
  }) async {
    final String id = viajeId.trim();
    if (id.isNotEmpty) {
      _viajesClienteDescartadosSesion.add(id);
      if (_flujoPostViajeClienteViajeId == id) {
        cerrarFlujoPostViajeCliente();
      }
      if (_viajeOperativoClienteConocido == id) {
        _viajeOperativoClienteConocido = '';
      }
      if (_viajeIdPausaVoluntariaCliente == id) {
        _viajeIdPausaVoluntariaCliente = '';
      }
      if (_forzarInicioClienteShellForzadoViajeId == id) {
        cancelarForzarInicioClienteShellForzado();
      }
      _bootstrapViajeCliente.remove(id);
    }
    cancelarForzarInicioClienteShell();
    _bannerPausaGraciaHastaMs = 0;
    cancelarMantenimientoOverlayViaje();
    final String u = (uid ?? FirebaseAuth.instance.currentUser?.uid ?? '')
        .trim();
    if (u.isNotEmpty) {
      unawaited(RaiLocalReadCache.clearActiveTripId(u));
      unawaited(limpiarPausaVoluntariaClientePersistida(u));
      try {
        await _limpiarViajeActivoFirestore(u);
      } catch (e) {
        print('[VIAJE_ACTIVO] liberarClienteTrasViajeEliminado limpiar uid: $e');
      }
    }
    notificarRebuildShell();
    print('[VIAJE_ACTIVO] liberarClienteTrasViajeEliminado ($id)');
  }

  static Future<String> _leerViajeActivoIdUsuario(String uid) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> userSnap =
          await _db.collection('usuarios').doc(uid.trim()).get(
                const GetOptions(source: Source.server),
              );
      return (userSnap.data()?['viajeActivoId'] ?? '').toString().trim();
    } catch (e) {
      print('[VIAJE_ACTIVO] _leerViajeActivoIdUsuario: $e');
      return '';
    }
  }

  /// Al abrir home / banner: limpia `viajeActivoId` huérfano o pausa fantasma.
  static Future<bool> reconciliarViajeActivoHuerfanoCliente(String uid) async {
    final String u = uid.trim();
    if (u.isEmpty) return false;

    if (retomarClienteEnCurso) {
      print(
        '[VIAJE_ACTIVO] reconciliarViajeActivoHuerfanoCliente omitido (viaje montado)',
      );
      return false;
    }

    // Pausa voluntaria (flecha atrás): el viaje sigue en servidor; no limpiar.
    if (clientePostViajeEnHome) {
      print(
        '[VIAJE_ACTIVO] reconciliarViajeActivoHuerfanoCliente omitido (post-viaje)',
      );
      return false;
    }

    final String activoFirestore = await _leerViajeActivoIdUsuario(u);
    final String vid = resolverViajeIdClienteParaPausa(
      preferido: activoFirestore,
    );
    if (vid.isEmpty) {
      if (_viajeIdPausaVoluntariaCliente.isNotEmpty ||
          _viajeOperativoClienteConocido.isNotEmpty ||
          debeForzarInicioClienteShell) {
        cancelarForzarInicioClienteShell();
        _viajeIdPausaVoluntariaCliente = '';
        _viajeOperativoClienteConocido = '';
        _bannerPausaGraciaHastaMs = 0;
        notificarRebuildShell();
      }
      return false;
    }
    if (viajeClienteDescartadoEnSesion(vid)) return true;

    final bool ausente =
        await ViajesRepo.viajeDocAusenteOInaccesibleParaCliente(vid);
    if (ausente) {
      await liberarClienteTrasViajeEliminado(vid, uid: u);
      return true;
    }

    if (await viajeDocSigueOperativoParaCliente(vid, u)) {
      return false;
    }

    await liberarClienteTrasViajeEliminado(vid, uid: u);
    return true;
  }

  /// Confirma en servidor que el documento del viaje ya no existe (o el uid ya no lo referencia).
  static Future<bool> confirmarViajeAusenteEnFirestore(
    String viajeId, {
    String? uid,
  }) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return true;

    for (int i = 0; i < 3; i++) {
      try {
        final DocumentSnapshot<Map<String, dynamic>> snap =
            await _db.collection('viajes').doc(id).get(
                  const GetOptions(source: Source.server),
                );
        if (!snap.exists) return true;
        return false;
      } on FirebaseException catch (e) {
        if (!_esFirestorePermisoDenegado(e)) rethrow;
      } catch (e) {
        if (!_esFirestorePermisoDenegado(e)) {
          print('[VIAJE_ACTIVO] confirmarViajeAusenteEnFirestore: $e');
        }
      }
      if (i < 2) {
        await Future<void>.delayed(Duration(milliseconds: 450 * (i + 1)));
      }
    }

    final String u = (uid ?? FirebaseAuth.instance.currentUser?.uid ?? '')
        .trim();
    if (u.isNotEmpty) {
      if (await ViajesRepo.viajeDocAusenteOInaccesibleParaCliente(id)) {
        return true;
      }
    }

    return false;
  }

  static void liberarClienteTrasCancelacionOViajeTerminal(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _viajesClienteDescartadosSesion.add(id);
    if (_flujoPostViajeClienteViajeId == id) {
      cerrarFlujoPostViajeCliente();
    }
    if (_viajeOperativoClienteConocido == id) {
      _viajeOperativoClienteConocido = '';
    }
    if (_viajeIdPausaVoluntariaCliente == id) {
      _viajeIdPausaVoluntariaCliente = '';
    }
    if (_forzarInicioClienteShellForzadoViajeId == id) {
      cancelarForzarInicioClienteShellForzado();
    }
    _retomarClienteEnCurso = false;
    _bootstrapViajeCliente.remove(id);
    cancelarSupresionOverlayReservaLejanaEnHome(id);
    cerrarBlindajeEntradaViajeEnCurso();
    cancelarMantenimientoOverlayViaje(forzar: true);
    _bannerPausaGraciaHastaMs = 0;
    notificarRebuildShell();
  }

  /// Tras cancelar en servidor: quita overlay/caché y deja el home estable.
  static Future<void> completarSalidaHomeTrasCancelarViajeCliente(
    String viajeId, {
    String? uid,
  }) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    liberarClienteTrasCancelacionOViajeTerminal(id);
    // Tras cancelar el cliente debe poder pedir otro viaje; no usar el gate
    // de «volver a RAI» que bloquea Programar / Pedir ahora.
    cancelarForzarInicioClienteShell();
    ClienteShellNavBridge.ocultarViajeEnCursoEnShell();
    final String u =
        (uid ?? FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    if (u.isNotEmpty) {
      unawaited(RaiLocalReadCache.clearActiveTripId(u));
      try {
        await _limpiarViajeActivoFirestore(u);
      } catch (e) {
        print(
          '[VIAJE_ACTIVO] completarSalidaHomeTrasCancelar limpiar uid: $e',
        );
      }
      unawaited(
        ViajesRepo.reconciliarEnlaceClienteTrasCancelacion(
          uidCliente: u,
          viajeId: id,
        ),
      );
    }
    cancelarForzarInicioClienteShellForzado();
    notificarRebuildShell();
  }

  static void sembrarBootstrapViajeCliente(
    String viajeId,
    Map<String, dynamic> data,
  ) {
    final String id = viajeId.trim();
    if (id.isEmpty || data.isEmpty) return;
    _bootstrapViajeCliente[id] = Map<String, dynamic>.from(data);
  }

  static Map<String, dynamic>? tomarBootstrapViajeCliente(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return null;
    return _bootstrapViajeCliente.remove(id);
  }

  /// Solo pruebas: reinicia banderas de creación / entrada a viaje en curso.
  @visibleForTesting
  static void reiniciarEstadoCreacionViajePruebas() {
    _clienteChequeoDuplicadoPedidoOkAt = null;
    _clienteCreandoViajeDepth = 0;
    _clienteCreandoReservaProgramadaDepth = 0;
    _clienteFlujoSolicitudViajeDepth = 0;
    _clienteBlindajeEntradaCursoHastaMs = 0;
    _mantenerOverlayViajeHastaMs = 0;
    _viajeOperativoClienteConocido = '';
    _retomarClienteEnCurso = false;
    _suprimirOverlayReservaLejanaEnHomeHastaMs = 0;
    _suprimirOverlayReservaLejanaViajeId = '';
  }

  /// Simula `crearViajePendiente` + sembrado sin Firebase (solo unit tests).
  @visibleForTesting
  static void sembrarEntradaViajeCursoTrasConfirmarPruebas(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _viajeOperativoClienteConocido = id;
    _retomarClienteEnCurso = true;
    _armarBlindajeEntradaViajeEnCurso();
    restablecerClienteFlujoSolicitudViaje();
    mantenerOverlayViajeEnShell(const Duration(minutes: 30));
  }

  static Map<String, dynamic>? peekResumenViajeCliente(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return null;
    final Map<String, dynamic>? d = _bootstrapViajeCliente[id];
    if (d == null) return null;
    return Map<String, dynamic>.from(d);
  }
}
