/// División **mapa vs panel inferior** en viaje en curso (cliente).
/// Evita duplicar conductor, PIN y acciones en la misma pantalla.
enum ClienteViajeFaseNavegacion {
  esperaConductor,
  pickup,
  abordoPin,
  enRuta,
  legacy,
}

class ClienteViajeFaseNavegacionResolver {
  ClienteViajeFaseNavegacionResolver._();

  static ClienteViajeFaseNavegacion resolve({
    required bool esperandoConductor,
    required bool fasePickupConductor,
    required bool faseAbordoPin,
    required bool faseEnRuta,
  }) {
    if (faseAbordoPin) return ClienteViajeFaseNavegacion.abordoPin;
    if (faseEnRuta) return ClienteViajeFaseNavegacion.enRuta;
    if (fasePickupConductor) return ClienteViajeFaseNavegacion.pickup;
    if (esperandoConductor) return ClienteViajeFaseNavegacion.esperaConductor;
    return ClienteViajeFaseNavegacion.legacy;
  }
}

class ClienteViajeFaseNavegacionUi {
  const ClienteViajeFaseNavegacionUi({
    required this.fase,
    required this.chipConductorEnMapa,
    required this.pinHeroEnMapa,
    required this.panelConductorEnSheet,
    required this.pinVerificacionEnSheet,
    required this.accionesViajeAlInicioSheet,
    required this.accionesViajeAlFinalSheet,
    required this.incluirTripInfoEnSheet,
    required this.hintSheetSuperior,
    required this.ocultarBotonTocaPinFlotanteEnMapa,
    required this.reforzarComunicacionEnStickySheet,
    required this.ocultarVolverARaiEnSticky,
  });

  final ClienteViajeFaseNavegacion fase;

  /// Chip ETA + Llamar/Chat arriba del mapa.
  final bool chipConductorEnMapa;

  /// Barra fija con PIN (fase abordo).
  final bool pinHeroEnMapa;

  /// Panel grande del conductor dentro del sheet.
  final bool panelConductorEnSheet;

  /// Bloque PIN dentro del sheet (evitar si ya está en el mapa).
  final bool pinVerificacionEnSheet;

  /// Volver a RAI + Cancelar al **inicio** del sheet.
  final bool accionesViajeAlInicioSheet;

  /// Volver a RAI + Cancelar (+ navegar destino si aplica) al **final**.
  final bool accionesViajeAlFinalSheet;

  final bool incluirTripInfoEnSheet;
  final String? hintSheetSuperior;

  /// Menos ruido sobre el mapa cuando el chip ya guía al usuario.
  final bool ocultarBotonTocaPinFlotanteEnMapa;

  final bool reforzarComunicacionEnStickySheet;
  final bool ocultarVolverARaiEnSticky;

  factory ClienteViajeFaseNavegacionUi.para(ClienteViajeFaseNavegacion fase) {
    switch (fase) {
      case ClienteViajeFaseNavegacion.esperaConductor:
        return ClienteViajeFaseNavegacionUi(
          fase: fase,
          chipConductorEnMapa: false,
          pinHeroEnMapa: false,
          panelConductorEnSheet: false,
          pinVerificacionEnSheet: false,
          accionesViajeAlInicioSheet: true,
          accionesViajeAlFinalSheet: false,
          incluirTripInfoEnSheet: true,
          hintSheetSuperior:
              'Buscando conductor. Usá el mapa; en este panel elegís pago y podés cancelar.',
          ocultarBotonTocaPinFlotanteEnMapa: false,
          reforzarComunicacionEnStickySheet: false,
          ocultarVolverARaiEnSticky: false,
        );
      case ClienteViajeFaseNavegacion.pickup:
        return ClienteViajeFaseNavegacionUi(
          fase: fase,
          chipConductorEnMapa: true,
          pinHeroEnMapa: false,
          panelConductorEnSheet: false,
          pinVerificacionEnSheet: false,
          accionesViajeAlInicioSheet: false,
          accionesViajeAlFinalSheet: true,
          incluirTripInfoEnSheet: true,
          hintSheetSuperior:
              'Conductor en el mapa. Subí o bajá la tarjeta desde la barrita gris.',
          ocultarBotonTocaPinFlotanteEnMapa: true,
          reforzarComunicacionEnStickySheet: false,
          ocultarVolverARaiEnSticky: false,
        );
      case ClienteViajeFaseNavegacion.abordoPin:
        return ClienteViajeFaseNavegacionUi(
          fase: fase,
          chipConductorEnMapa: false,
          pinHeroEnMapa: true,
          panelConductorEnSheet: false,
          pinVerificacionEnSheet: false,
          accionesViajeAlInicioSheet: false,
          accionesViajeAlFinalSheet: true,
          incluirTripInfoEnSheet: false,
          hintSheetSuperior: null,
          ocultarBotonTocaPinFlotanteEnMapa: true,
          reforzarComunicacionEnStickySheet: false,
          ocultarVolverARaiEnSticky: true,
        );
      case ClienteViajeFaseNavegacion.enRuta:
        return ClienteViajeFaseNavegacionUi(
          fase: fase,
          chipConductorEnMapa: true,
          pinHeroEnMapa: false,
          panelConductorEnSheet: false,
          pinVerificacionEnSheet: false,
          accionesViajeAlInicioSheet: false,
          accionesViajeAlFinalSheet: true,
          incluirTripInfoEnSheet: true,
          hintSheetSuperior:
              'Mapa arriba; pago y detalles acá. Deslizá con la barrita gris.',
          ocultarBotonTocaPinFlotanteEnMapa: true,
          reforzarComunicacionEnStickySheet: false,
          ocultarVolverARaiEnSticky: false,
        );
      case ClienteViajeFaseNavegacion.legacy:
        return ClienteViajeFaseNavegacionUi(
          fase: fase,
          chipConductorEnMapa: false,
          pinHeroEnMapa: false,
          panelConductorEnSheet: true,
          pinVerificacionEnSheet: true,
          accionesViajeAlInicioSheet: true,
          accionesViajeAlFinalSheet: false,
          incluirTripInfoEnSheet: true,
          hintSheetSuperior: null,
          ocultarBotonTocaPinFlotanteEnMapa: false,
          reforzarComunicacionEnStickySheet: false,
          ocultarVolverARaiEnSticky: false,
        );
    }
  }
}