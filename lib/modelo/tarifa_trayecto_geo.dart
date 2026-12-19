/// Capa de diagnóstico geográfico (Fase 3B). No participa en el cálculo de precio.
library;

/// Tipo geográfico del trayecto (independiente del umbral económico de km).
enum TarifaTrayectoTipo {
  intraSector,
  intraCiudad,
  interMunicipal,
  interProvincial,
  indeterminado,
}

enum TarifaTrayectoConfianza {
  alta,
  media,
  baja,
  ninguna,
}

enum TarifaTrayectoGeoFuente {
  /// Campos administrativos ya resueltos (p. ej. Places / geocoding inyectado).
  estructurada,
  /// Componentes tipo Google `address_components`.
  googleAddressComponents,
  /// Sin datos administrativos suficientes.
  ninguna,
}

/// Ubicación normalizada para clasificación (no usar texto libre del usuario).
class TarifaTrayectoGeoUbicacion {
  const TarifaTrayectoGeoUbicacion({
    this.provincia,
    this.municipio,
    this.sector,
    this.localidad,
    this.lat,
    this.lon,
    this.fuente = TarifaTrayectoGeoFuente.estructurada,
  });

  final String? provincia;
  final String? municipio;
  final String? sector;
  final String? localidad;
  final double? lat;
  final double? lon;
  final TarifaTrayectoGeoFuente fuente;

  bool get tieneCoordenadasValidas =>
      lat != null &&
      lon != null &&
      lat!.isFinite &&
      lon!.isFinite &&
      lat!.abs() <= 90 &&
      lon!.abs() <= 180;

  bool get tieneDivisionAdministrativa =>
      _noVacio(provincia) || _noVacio(municipio);

  bool get tieneSector => _noVacio(sector);

  static bool _noVacio(String? s) => s != null && s.trim().isNotEmpty;
}

class TarifaTrayectoClasificacion {
  const TarifaTrayectoClasificacion({
    required this.tipoTrayecto,
    required this.interurbanoLargo,
    required this.distanciaRutaKm,
    required this.umbralInterurbanoKm,
    required this.confianza,
    required this.motivo,
    required this.fuenteGeo,
    this.origen,
    this.destino,
    this.distanciaLineaRectaKm,
    this.duracionRutaSegundos,
    this.tipoServicio,
    this.dentroRepublicaDominicana,
    this.granAreaMetropolitana,
    this.zonaPremiumId,
    this.zonaDificilId,
    this.codigoProvinciaOrigen,
    this.codigoProvinciaDestino,
  });

  final TarifaTrayectoTipo tipoTrayecto;
  /// Condición de distancia (motor actual: km > umbral tramos). Independiente del tipo geográfico.
  final bool interurbanoLargo;
  final double distanciaRutaKm;
  final double umbralInterurbanoKm;
  final TarifaTrayectoConfianza confianza;
  final String motivo;
  final TarifaTrayectoGeoFuente fuenteGeo;
  final TarifaTrayectoGeoUbicacion? origen;
  final TarifaTrayectoGeoUbicacion? destino;
  final double? distanciaLineaRectaKm;
  final int? duracionRutaSegundos;
  final String? tipoServicio;
  final bool? dentroRepublicaDominicana;
  /// Ej. `metro_santo_domingo` cuando ambos extremos están en DN + provincia Santo Domingo.
  final String? granAreaMetropolitana;
  final String? zonaPremiumId;
  final String? zonaDificilId;
  final String? codigoProvinciaOrigen;
  final String? codigoProvinciaDestino;

  Map<String, dynamic> toDesgloseDiagnostico() => <String, dynamic>{
        'tipoTrayecto': tipoTrayecto.name,
        'interurbanoLargo': interurbanoLargo,
        'distanciaRutaKm': distanciaRutaKm,
        'umbralInterurbanoKm': umbralInterurbanoKm,
        'confianza': confianza.name,
        'motivo': motivo,
        'fuenteGeo': fuenteGeo.name,
        if (origen?.provincia != null) 'origenProvincia': origen!.provincia,
        if (origen?.municipio != null) 'origenMunicipio': origen!.municipio,
        if (origen?.sector != null) 'origenSector': origen!.sector,
        if (destino?.provincia != null) 'destinoProvincia': destino!.provincia,
        if (destino?.municipio != null) 'destinoMunicipio': destino!.municipio,
        if (destino?.sector != null) 'destinoSector': destino!.sector,
        if (distanciaLineaRectaKm != null)
          'distanciaLineaRectaKm': distanciaLineaRectaKm,
        if (duracionRutaSegundos != null)
          'duracionRutaSegundos': duracionRutaSegundos,
        if (tipoServicio != null) 'tipoServicio': tipoServicio,
        if (dentroRepublicaDominicana != null)
          'dentroRepublicaDominicana': dentroRepublicaDominicana,
        if (granAreaMetropolitana != null)
          'granAreaMetropolitana': granAreaMetropolitana,
        if (zonaPremiumId != null) 'zonaPremiumId': zonaPremiumId,
        if (zonaDificilId != null) 'zonaDificilId': zonaDificilId,
        if (codigoProvinciaOrigen != null)
          'codigoProvinciaOrigen': codigoProvinciaOrigen,
        if (codigoProvinciaDestino != null)
          'codigoProvinciaDestino': codigoProvinciaDestino,
      };
}