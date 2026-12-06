// lib/utils/calculos/estados.dart
class EstadosViaje {
  // ====== Estados base (normalizados) ======
  static const String pendiente = 'pendiente';
  static const String pendientePago = 'pendiente_pago';
  static const String aceptado = 'aceptado';
  static const String enCaminoPickup = 'en_camino_pickup';
  static const String aBordo = 'a_bordo';
  static const String enCurso = 'en_curso';
  static const String completado = 'completado';
  static const String cancelado = 'cancelado';
  static const String rechazado = 'rechazado';

  // Corporativo: espera / bloqueo de código en origen
  static const String enOrigenEsperandoCodigo = 'en_origen_esperando_codigo';
  static const String esperandoCodigoEncargado = 'esperando_codigo_encargado';
  static const String pendienteCodigo = 'pendiente_codigo';
  static const String codigoBloqueado = 'codigo_bloqueado';
  static const String canceladoPorTiempo = 'cancelado_por_tiempo';

  // ====== Compatibilidad con variantes antiguas ======
  static const Set<String> _aliasAceptado = {
    'aceptado',
    'asignado',
  };

  static const Set<String> _aliasEnCaminoPickup = {
    'en_camino_pickup',
    'en_camino',
    'encaminopickup',
    'encamino_pickup',
    'encamino',
    'encamino al pickup',
    'encaminoalpickup',
    'encaminopick-up',
    'encaminopick_up',
    'encaminopick up',
    'encaminoalpick',
    'encaminopick',
    'encaminoalpikup',
    'encaminopikup',
  };

  static const Set<String> _aliasABordo = {
    'a_bordo',
    'abordo',
    'a bordo',
  };

  static const Set<String> _aliasEnCurso = {
    'en_curso',
    'encurso',
    'en curso',
    'encurzo',
  };

  static const Set<String> _aliasPendiente = {
    'pendiente',
    'buscando',
  };

  static const Set<String> _aliasCompletado = {
    'completado',
    'finalizado',
  };

  static const Set<String> _aliasCancelado = {
    'cancelado',
    'cancelado_cliente',
    'cancelado_por_tiempo',
    'cancelado_gira',
    'cancelado_admin',
    'cancelado_por_admin',
  };

  // ====== Conjuntos útiles ======
  static const Set<String> activos = {
    aceptado,
    enCaminoPickup,
    aBordo,
    enCurso,
  };

  static const Set<String> terminales = {
    completado,
    cancelado,
    rechazado,
  };

  // ====== Normalización ======
  static String normalizar(String estado) {
    final s = (estado.isEmpty ? '' : estado.trim().toLowerCase());

    if (_aliasAceptado.contains(s)) return aceptado;
    if (_aliasPendiente.contains(s)) return pendiente;
    if (_aliasEnCaminoPickup.contains(s)) return enCaminoPickup;
    if (_aliasABordo.contains(s)) return aBordo;
    if (_aliasEnCurso.contains(s)) return enCurso;
    if (_aliasCompletado.contains(s)) return completado;
    if (_aliasCancelado.contains(s)) return cancelado;

    switch (s) {
      case pendiente:
        return pendiente;
      case pendientePago:
        return pendientePago;
      case aceptado:
        return aceptado;
      case enCaminoPickup:
        return enCaminoPickup;
      case aBordo:
        return aBordo;
      case enCurso:
        return enCurso;
      case completado:
        return completado;
      case cancelado:
        return cancelado;
      case rechazado:
        return rechazado;
      case enOrigenEsperandoCodigo:
        return enOrigenEsperandoCodigo;
      case esperandoCodigoEncargado:
        return esperandoCodigoEncargado;
      case pendienteCodigo:
        return pendienteCodigo;
      case codigoBloqueado:
        return codigoBloqueado;
      case canceladoPorTiempo:
        return canceladoPorTiempo;
      default:
        return pendiente;
    }
  }

  // ====== Helpers booleanos ======
  static bool esPendiente(String e) => normalizar(e) == pendiente;
  static bool esPendientePago(String e) => normalizar(e) == pendientePago;

  // 🔥 CORREGIDO: esAceptado incluye tanto aceptado como en_camino_pickup
  static bool esAceptado(String e) {
    final n = normalizar(e);
    return n == aceptado || n == enCaminoPickup;
  }

  static bool esEnCaminoPickup(String e) => normalizar(e) == enCaminoPickup;
  static bool esAbordo(String e) => normalizar(e) == aBordo;
  static bool esEnCurso(String e) => normalizar(e) == enCurso;

  /// Corporativo: pantalla de PIN antes de iniciar ruta.
  static bool esEsperandoCodigoCorporativo(String e) {
    final n = normalizar(e);
    return n == aBordo ||
        n == enOrigenEsperandoCodigo ||
        n == pendienteCodigo;
  }

  static bool esCodigoCorpTerminal(String e) {
    final n = normalizar(e);
    return n == codigoBloqueado ||
        n == canceladoPorTiempo ||
        n == esperandoCodigoEncargado;
  }
  /// Callable de cierre contable: acepta `en_curso` o `a_bordo` (PIN verificado sin bug de transición).
  static bool taxistaPuedeInvocarFinalizar(String e) =>
      esEnCurso(e) || esAbordo(e);

  /// Misma callable que [taxistaPuedeInvocarFinalizar], pero la UI solo ofrece
  /// «Finalizar» en `a_bordo` cuando el PIN ya está verificado (motor/turismo/programado).
  static bool taxistaMuestraPanelFinalizarViaje(
    String estadoNorm, {
    required bool codigoVerificado,
  }) {
    final String e = normalizar(estadoNorm);
    if (esEnCurso(e)) return true;
    if (esAbordo(e) && codigoVerificado) return true;
    return false;
  }

  /// Tras volver de navegación externa: reanudar stream GPS si el taxista puede estar yendo al destino.
  static bool taxistaReanudaGpsStreamTrasResume(
    String estadoNorm, {
    required bool codigoVerificado,
  }) =>
      taxistaMuestraPanelFinalizarViaje(estadoNorm,
          codigoVerificado: codigoVerificado);
  static bool esCompletado(String e) => normalizar(e) == completado;
  static bool esCancelado(String e) {
    final n = normalizar(e);
    return n == cancelado || n == canceladoPorTiempo;
  }
  static bool esRechazado(String e) => normalizar(e) == rechazado;

  static bool esActivo(String e) => activos.contains(normalizar(e));
  static bool esTerminal(String e) => terminales.contains(normalizar(e));

  /// Turismo/pool: si `aceptado==true` pero el doc aún dice `pendiente_admin`,
  /// la UI del taxista debe tratarlo como `aceptado`.
  static String estadoOperativoViaje({
    required String estadoRaw,
    required bool aceptado,
    required bool completado,
  }) {
    final String base = normalizar(
      estadoRaw.isNotEmpty
          ? estadoRaw
          : (completado
              ? EstadosViaje.completado
              : (aceptado ? EstadosViaje.aceptado : EstadosViaje.pendiente)),
    );
    if (aceptado &&
        (base == pendiente ||
            base == pendientePago ||
            estadoRaw.trim().toLowerCase() == 'pendiente_admin')) {
      return EstadosViaje.aceptado;
    }
    return base;
  }

  /// Cliente/taxista vía app: no cancelar tras abordar o en ruta (anti‑fraude).
  static bool esEstadoSinCancelacionApp(String e) {
    final String n = normalizar(e);
    return n == aBordo || n == enCurso;
  }

  /// Estados en los que cliente y taxista pueden cancelar antes de abordar
  /// (misma lista que Cloud Functions `cancelarViaje*Seguro`).
  static const Set<String> estadosCancelablesAntesAbordarApp = {
    pendiente,
    pendientePago,
    'pendiente_admin',
    'buscando',
    'disponible',
    aceptado,
    enCaminoPickup,
    enOrigenEsperandoCodigo,
    esperandoCodigoEncargado,
    pendienteCodigo,
  };

  /// Cancelación permitida desde la app (cliente o taxista) antes de abordar.
  static bool estadoEsCancelableApp(String estadoRaw) {
    final String n = normalizar(estadoRaw);
    if (n == completado || n == cancelado || n == rechazado) return false;
    if (esEstadoSinCancelacionApp(estadoRaw)) return false;
    return estadosCancelablesAntesAbordarApp.contains(n);
  }

  /// Si el botón “Cancelar viaje” debe mostrarse al cliente.
  static bool clientePuedeCancelarViajeDesdeApp(String estadoRaw) {
    return estadoEsCancelableApp(estadoRaw);
  }

  /// Taxista/chofer turismo: antes de abordar, o a bordo sin PIN verificado (salida sin fraude).
  static bool taxistaPuedeCancelarViajeDesdeApp(
    String estadoRaw, {
    bool codigoVerificado = false,
  }) {
    final String n = normalizar(estadoRaw);
    if (n == aBordo && !codigoVerificado) return true;
    return clientePuedeCancelarViajeDesdeApp(estadoRaw);
  }

  static const String mensajeNoCancelarViajeTrasAbordarApp =
      'Una vez el cliente está a bordo o el viaje está en curso, no se puede cancelar desde la app. '
      'Si hay una emergencia o un incidente grave, contacta a soporte de la plataforma.';

  // ====== Transiciones válidas ======
  static const Map<String, List<String>> _transiciones = {
    pendiente: [aceptado, enCaminoPickup, cancelado, pendientePago],
    pendientePago: [pendiente, cancelado],
    // Permite ir directo a abordo (p. ej. Bola Ahorro / espejo sin paso intermedio en UI).
    aceptado: [enCaminoPickup, aBordo, cancelado],
    enCaminoPickup: [aBordo, cancelado],
    aBordo: [enCurso, cancelado],
    enCurso: [completado, cancelado],
    completado: [],
    cancelado: [],
    rechazado: [],
  };

  static bool puedeTransicionar(String de, String a) {
    final from = normalizar(de);
    final to = normalizar(a);
    final lista = _transiciones[from];
    return lista != null && lista.contains(to);
  }

  // ====== Texto para UI ======
  static String descripcion(String estado) {
    final String raw = estado.trim().toLowerCase();
    if (raw == 'pendiente_admin') {
      return 'Solicitud enviada — asignación por administración';
    }
    switch (normalizar(estado)) {
      case pendiente:
        return 'Pendiente';
      case pendientePago:
        return 'Pendiente de pago';
      case aceptado:
        return 'Aceptado';
      case enCaminoPickup:
        return 'Ir a buscar cliente';
      case aBordo:
        return 'Cliente a bordo';
      case enCurso:
        return 'En curso';
      case completado:
        return 'Completado';
      case cancelado:
        return 'Cancelado';
      case rechazado:
        return 'Rechazado';
      default:
        return 'Estado desconocido';
    }
  }
}
