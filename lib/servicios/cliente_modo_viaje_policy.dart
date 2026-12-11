import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flygo_nuevo/servicios/asignacion_turismo_repo.dart';
import 'package:flygo_nuevo/servicios/bola_modo_operativo_policy.dart';
import 'package:flygo_nuevo/utils/calculos/estados.dart';
import 'package:flygo_nuevo/utils/trip_publish_windows.dart';
import 'package:flygo_nuevo/utils/viaje_pool_taxista_gate.dart';

/// Modo de pantalla cliente — única fuente de verdad (Fase A).
enum ClienteModoPantalla {
  homeLibre,
  reservaEspera,
  operativoEnCurso,
  turismoEspera,
  postViaje,
}

/// Contexto opcional al resolver (confirmar, stream, cold start).
enum ClienteModoViajeIntencion {
  evaluarDoc,
  confirmarTabAhora,
  confirmarProgramado,
  streamOverlay,
}

/// Decide qué experiencia mostrar sin inferir solo por `viajeActivoId`.
///
/// **Fase D (pool):** cuando `publishAt` vence, el modo pasa de [reservaEspera] a
/// [operativoEnCurso] (ventana abierta + recogida ≤45 min). Push FCM:
/// `functions` → [scheduledNotifyClienteViajeProgramadoEnPool]
/// («Tu viaje ya está en búsqueda de conductor»). En app: [ClienteEntradaViajeCursoCoordinator.abrirOverlaySiPolicyOperativo].
abstract final class ClienteModoViajePolicy {
  ClienteModoViajePolicy._();

  static ClienteModoPantalla resolver({
    Map<String, dynamic>? viajeDoc,
    Map<String, dynamic>? usuarioData,
    String? uidCliente,
    ClienteModoViajeIntencion intencion = ClienteModoViajeIntencion.evaluarDoc,
    bool postViajeEnHome = false,
  }) {
    if (postViajeEnHome) {
      return ClienteModoPantalla.postViaje;
    }

    if (intencion == ClienteModoViajeIntencion.confirmarTabAhora) {
      return ClienteModoPantalla.operativoEnCurso;
    }

    Map<String, dynamic>? doc = viajeDoc;
    if (doc == null || doc.isEmpty) {
      final String vid = (usuarioData?['viajeActivoId'] ?? '')
          .toString()
          .trim();
      if (vid.isEmpty) {
        return ClienteModoPantalla.homeLibre;
      }
      return ClienteModoPantalla.homeLibre;
    }

    final String uid = _uidDesdeArgs(uidCliente, usuarioData, doc);
  final String st =
        EstadosViaje.normalizar((doc['estado'] ?? '').toString());
    if (doc['completado'] == true || EstadosViaje.esTerminal(st)) {
      return ClienteModoPantalla.homeLibre;
    }
    if (doc['rechazado'] == true) {
      return ClienteModoPantalla.homeLibre;
    }

    if (AsignacionTurismoRepo.viajeTurismoEsperandoChofer(doc)) {
      return ClienteModoPantalla.turismoEspera;
    }

    // Bola acordada: overlay viaje en curso aunque `bolaNegociacionAbierta` en caché.
    if (ViajePoolTaxistaGate.esViajeEspejoBolaParaFlujo(doc) &&
        BolaModoOperativoPolicy.espejoListo(doc)) {
      return ClienteModoPantalla.operativoEnCurso;
    }

    // Espejo Bola en negociación: no overlay taxi (tablero Bola a pantalla completa).
    if (ViajePoolTaxistaGate.debeUsarFlujoBolaPuebloEnLugarDeViajeEnCurso(doc)) {
      return ClienteModoPantalla.homeLibre;
    }

    if (_docEsPedidoAhora(doc)) {
      return ClienteModoPantalla.operativoEnCurso;
    }

    if (EstadosViaje.activos.contains(st)) {
      return ClienteModoPantalla.operativoEnCurso;
    }

    final String taxistaId =
        (doc['uidTaxista'] ?? doc['taxistaId'] ?? '').toString().trim();
    if (taxistaId.isNotEmpty || doc['aceptado'] == true) {
      return ClienteModoPantalla.operativoEnCurso;
    }

    if (_modoReservaEsperaPorDoc(doc, uid)) {
      return ClienteModoPantalla.reservaEspera;
    }

    if (_recogidaCasiInmediata(doc)) {
      return ClienteModoPantalla.operativoEnCurso;
    }

    if (intencion == ClienteModoViajeIntencion.confirmarProgramado &&
        _docMarcadoProgramado(doc)) {
      return ClienteModoPantalla.reservaEspera;
    }

    return ClienteModoPantalla.operativoEnCurso;
  }

  static bool esReservaEspera({
    required Map<String, dynamic> viajeDoc,
    String? uidCliente,
  }) =>
      resolver(viajeDoc: viajeDoc, uidCliente: uidCliente) ==
      ClienteModoPantalla.reservaEspera;

  static bool debeMostrarOverlayOperativo({
    required Map<String, dynamic> viajeDoc,
    String? uidCliente,
  }) {
    final ClienteModoPantalla modo = resolver(
      viajeDoc: viajeDoc,
      uidCliente: uidCliente,
    );
    return modo == ClienteModoPantalla.operativoEnCurso ||
        modo == ClienteModoPantalla.turismoEspera;
  }

  static bool _modoReservaEsperaPorDoc(Map<String, dynamic> data, String uid) {
    if (_docEsPedidoAhora(data)) return false;
    if (_recogidaCasiInmediata(data) &&
        _ventanaPublicacionYAceptacionOk(data)) {
      return false;
    }

    if (_docMarcadoProgramado(data) &&
        data['activo'] != true &&
        !_ventanaPublicacionYAceptacionOk(data)) {
      return true;
    }

    if (uid.isNotEmpty && _reservaProgramadaNoBloqueaOperativoAhora(data, uid)) {
      return true;
    }

    final DateTime pickup = _fechaHoraDeViaje(data);
    final DateTime umbral = DateTime.now().toUtc().add(
      const Duration(minutes: TripPublishWindows.poolLeadMinutesProgramado),
    );
    if (_docMarcadoProgramado(data) && pickup.isAfter(umbral)) {
      return true;
    }
    if (pickup.isAfter(umbral) && !_recogidaCasiInmediata(data)) {
      return true;
    }
    return false;
  }

  static bool _reservaProgramadaNoBloqueaOperativoAhora(
    Map<String, dynamic> data,
    String uid,
  ) {
    final String u = uid.trim();
    if (u.isEmpty) return false;
    if (!_usuarioEsClienteEnDoc(data, u)) return false;
    if (_docEsPedidoAhora(data)) return false;

    final String st =
        EstadosViaje.normalizar((data['estado'] ?? '').toString());
    if (data['completado'] == true || EstadosViaje.esTerminal(st)) {
      return false;
    }
    if (data['rechazado'] == true) return false;
    if (EstadosViaje.activos.contains(st)) return false;

    final String taxistaId =
        (data['uidTaxista'] ?? data['taxistaId'] ?? '').toString().trim();
    if (taxistaId.isNotEmpty) return false;
    if (data['aceptado'] == true) return false;

    if (_docMarcadoProgramado(data)) return true;

    final DateTime pickup = _fechaHoraDeViaje(data);
    if (pickup.isAfter(
      DateTime.now().toUtc().add(
        const Duration(minutes: TripPublishWindows.ahoraThresholdMinutes),
      ),
    )) {
      return true;
    }
    return false;
  }

  static bool _recogidaCasiInmediata(Map<String, dynamic> data) {
    final DateTime pickup = _fechaHoraDeViaje(data);
    return TripPublishWindows.esProgramadoRecogidaCasiInmediata(
      pickup.toUtc(),
      DateTime.now().toUtc(),
    );
  }

  static bool _ventanaPublicacionYAceptacionOk(Map<String, dynamic> data) {
    final now = DateTime.now();
    final DateTime fecha = _fechaHoraDeViaje(data);
    final DateTime acceptAfter = _acceptAfterDeViaje(data, fecha);
    if (now.isBefore(acceptAfter)) return false;

    final dynamic rawPublishAt = data['publishAt'];
    DateTime? publishAt;
    if (rawPublishAt is Timestamp) publishAt = rawPublishAt.toDate();
    if (rawPublishAt is DateTime) publishAt = rawPublishAt;
    if (rawPublishAt is String) publishAt = DateTime.tryParse(rawPublishAt);
    if (data['programado'] == true && publishAt == null) return false;
    if (publishAt != null && now.isBefore(publishAt)) return false;
    return true;
  }

  static DateTime _acceptAfterDeViaje(
    Map<String, dynamic> data,
    DateTime fechaHora,
  ) {
    final dynamic raw = data['acceptAfter'];
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) {
      final DateTime? p = DateTime.tryParse(raw);
      if (p != null) return p;
    }
    return TripPublishWindows.acceptAfterForScheduledPickup(
      fechaHora,
      DateTime.now(),
    );
  }

  static DateTime _fechaHoraDeViaje(Map<String, dynamic> data) {
    final dynamic raw = data['fechaHora'] ?? data['fecha_hora'];
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) {
      final DateTime? p = DateTime.tryParse(raw);
      if (p != null) return p;
    }
    return DateTime.now();
  }

  static String _uidDesdeArgs(
    String? uidCliente,
    Map<String, dynamic>? usuarioData,
    Map<String, dynamic> doc,
  ) {
    final String u1 = (uidCliente ?? '').trim();
    if (u1.isNotEmpty) return u1;
    final String u2 = (usuarioData?['uid'] ?? usuarioData?['clienteId'] ?? '')
        .toString()
        .trim();
    if (u2.isNotEmpty) return u2;
    return (doc['uidCliente'] ?? doc['clienteId'] ?? '').toString().trim();
  }

  static bool _usuarioEsClienteEnDoc(Map<String, dynamic> data, String uid) {
    final String u = uid.trim();
    return (data['uidCliente'] ?? '').toString().trim() == u ||
        (data['clienteId'] ?? '').toString().trim() == u;
  }

  static bool _docMarcadoProgramado(Map<String, dynamic> data) {
    final dynamic p = data['programado'];
    if (p == true) return true;
    if (p == 1) return true;
    final String s = (p ?? '').toString().trim().toLowerCase();
    return s == 'true' || s == '1';
  }

  static bool _docEsPedidoAhora(Map<String, dynamic> data) {
    final dynamic a = data['esAhora'];
    if (a == true) return true;
    if (a == 1) return true;
    final String s = (a ?? '').toString().trim().toLowerCase();
    return s == 'true' || s == '1';
  }
}