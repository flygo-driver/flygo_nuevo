import '../modelo/tarifa_modelo_nacional_rd.dart';
import '../modelo/tarifa_trayecto_geo.dart';
import 'geo_admin_rd_normalizador.dart';
import '../modelo/tarifas_tramos_config.dart';
import '../modelo/zonas_premium_rd.dart';

/// Clasificador geográfico nacional (diagnóstico). No altera precios.
abstract final class TarifaTrayectoClasificador {
  TarifaTrayectoClasificador._();

  static double umbralInterurbanoKmDefault({
    List<double>? tramosKm,
  }) {
    final cortes =
        tramosKm ?? TarifaModeloNacionalRd.tramosKm;
    return TarifasTramosConfig.umbralInterurbanoKm(cortes);
  }

  static TarifaTrayectoClasificacion clasificar({
    TarifaTrayectoGeoUbicacion? origen,
    TarifaTrayectoGeoUbicacion? destino,
    required double distanciaRutaKm,
    int? duracionRutaSegundos,
    String? tipoServicio,
    List<double>? tramosKm,
    double? umbralInterurbanoKm,
  }) {
    final umbral = umbralInterurbanoKm ??
        umbralInterurbanoKmDefault(tramosKm: tramosKm);
    final bool interurbanoLargo =
        distanciaRutaKm.isFinite && distanciaRutaKm > umbral;

    final double? lineaRecta = _distanciaLineaRectaKm(origen, destino);

    if (!_coordsValidas(origen) || !_coordsValidas(destino)) {
      return TarifaTrayectoClasificacion(
        tipoTrayecto: TarifaTrayectoTipo.indeterminado,
        interurbanoLargo: interurbanoLargo,
        distanciaRutaKm: distanciaRutaKm,
        umbralInterurbanoKm: umbral,
        confianza: TarifaTrayectoConfianza.ninguna,
        motivo: 'Coordenadas de origen o destino ausentes o inválidas',
        fuenteGeo: TarifaTrayectoGeoFuente.ninguna,
        origen: origen,
        destino: destino,
        distanciaLineaRectaKm: lineaRecta,
        duracionRutaSegundos: duracionRutaSegundos,
        tipoServicio: tipoServicio,
      );
    }

    final origenN = GeoAdminRdNormalizador.normalizarUbicacion(origen!);
    final destinoN = GeoAdminRdNormalizador.normalizarUbicacion(destino!);

    final geoOk = _geoConfiable(origenN, destinoN);
    if (!geoOk.confiable) {
      return TarifaTrayectoClasificacion(
        tipoTrayecto: TarifaTrayectoTipo.indeterminado,
        interurbanoLargo: interurbanoLargo,
        distanciaRutaKm: distanciaRutaKm,
        umbralInterurbanoKm: umbral,
        confianza: TarifaTrayectoConfianza.ninguna,
        motivo: geoOk.motivo,
        fuenteGeo: _fuenteCombinada(origenN, destinoN),
        origen: origenN,
        destino: destinoN,
        distanciaLineaRectaKm: lineaRecta,
        duracionRutaSegundos: duracionRutaSegundos,
        tipoServicio: tipoServicio,
      );
    }

    final cO = GeoAdminRdNormalizador.canonicalCodigoProvincia(origenN.provincia);
    final cD = GeoAdminRdNormalizador.canonicalCodigoProvincia(destinoN.provincia);
    final pO = cO ?? _norm(origenN.provincia);
    final pD = cD ?? _norm(destinoN.provincia);
    final mO = _norm(origenN.municipio);
    final mD = _norm(destinoN.municipio);
    final sO = _norm(origenN.sector);
    final sD = _norm(destinoN.sector);
    final etiquetaProv = GeoAdminRdNormalizador.nombreOficialDesdeCodigo(cO) ??
        origenN.provincia ??
        pO;

    if (pO != pD) {
      return _resultado(
        tipo: TarifaTrayectoTipo.interProvincial,
        confianza: geoOk.confianza,
        motivo: 'Provincias distintas: $etiquetaProv → ${GeoAdminRdNormalizador.nombreOficialDesdeCodigo(cD) ?? destinoN.provincia ?? pD}',
        interurbanoLargo: interurbanoLargo,
        distanciaRutaKm: distanciaRutaKm,
        umbral: umbral,
        origen: origenN,
        destino: destinoN,
        lineaRecta: lineaRecta,
        duracion: duracionRutaSegundos,
        tipoServicio: tipoServicio,
      );
    }

    if (mO != null && mD != null && mO != mD) {
      return _resultado(
        tipo: TarifaTrayectoTipo.interMunicipal,
        confianza: geoOk.confianza,
        motivo: 'Misma provincia ($etiquetaProv), municipios distintos: $mO → $mD',
        interurbanoLargo: interurbanoLargo,
        distanciaRutaKm: distanciaRutaKm,
        umbral: umbral,
        origen: origenN,
        destino: destinoN,
        lineaRecta: lineaRecta,
        duracion: duracionRutaSegundos,
        tipoServicio: tipoServicio,
      );
    }

    if (sO != null && sD != null && sO == sD && mO != null && mD != null) {
      return _resultado(
        tipo: TarifaTrayectoTipo.intraSector,
        confianza: geoOk.confianza,
        motivo: 'Mismo sector/barrio ($sO) en $mO',
        interurbanoLargo: interurbanoLargo,
        distanciaRutaKm: distanciaRutaKm,
        umbral: umbral,
        origen: origenN,
        destino: destinoN,
        lineaRecta: lineaRecta,
        duracion: duracionRutaSegundos,
        tipoServicio: tipoServicio,
      );
    }

    if (mO != null && mD != null && mO == mD) {
      return _resultado(
        tipo: TarifaTrayectoTipo.intraCiudad,
        confianza: _bajarSiFaltaSector(geoOk.confianza, sO, sD),
        motivo: sO != null && sD != null && sO != sD
            ? 'Mismo municipio ($mO), sectores distintos: $sO → $sD'
            : 'Mismo municipio ($mO); sector no disponible en uno o ambos puntos',
        interurbanoLargo: interurbanoLargo,
        distanciaRutaKm: distanciaRutaKm,
        umbral: umbral,
        origen: origenN,
        destino: destinoN,
        lineaRecta: lineaRecta,
        duracion: duracionRutaSegundos,
        tipoServicio: tipoServicio,
      );
    }

    return TarifaTrayectoClasificacion(
      tipoTrayecto: TarifaTrayectoTipo.indeterminado,
      interurbanoLargo: interurbanoLargo,
      distanciaRutaKm: distanciaRutaKm,
      umbralInterurbanoKm: umbral,
      confianza: TarifaTrayectoConfianza.baja,
      motivo: 'Provincia coincidente pero municipio no resuelto en ambos extremos',
      fuenteGeo: _fuenteCombinada(origenN, destinoN),
      origen: origenN,
      destino: destinoN,
      distanciaLineaRectaKm: lineaRecta,
      duracionRutaSegundos: duracionRutaSegundos,
      tipoServicio: tipoServicio,
    );
  }

  /// Referencia cruzada con zonas premium/difíciles (solo diagnóstico).
  static String? zonaPremiumIdEnTrayecto({
    TarifaTrayectoGeoUbicacion? origen,
    TarifaTrayectoGeoUbicacion? destino,
  }) {
    final z = ZonasPremiumRd.zonaEnTrayecto(
      latOrigen: origen?.lat,
      lonOrigen: origen?.lon,
      latDestino: destino?.lat,
      lonDestino: destino?.lon,
    );
    return z?.id;
  }

  static TarifaTrayectoClasificacion _resultado({
    required TarifaTrayectoTipo tipo,
    required TarifaTrayectoConfianza confianza,
    required String motivo,
    required bool interurbanoLargo,
    required double distanciaRutaKm,
    required double umbral,
    required TarifaTrayectoGeoUbicacion origen,
    required TarifaTrayectoGeoUbicacion destino,
    double? lineaRecta,
    int? duracion,
    String? tipoServicio,
  }) {
    final motivoFinal = interurbanoLargo
        ? '$motivo; distancia ruta ${distanciaRutaKm.toStringAsFixed(1)} km > umbral $umbral km (interurbanoLargo)'
        : motivo;
    return TarifaTrayectoClasificacion(
      tipoTrayecto: tipo,
      interurbanoLargo: interurbanoLargo,
      distanciaRutaKm: distanciaRutaKm,
      umbralInterurbanoKm: umbral,
      confianza: confianza,
      motivo: motivoFinal,
      fuenteGeo: _fuenteCombinada(origen, destino),
      origen: origen,
      destino: destino,
      distanciaLineaRectaKm: lineaRecta,
      duracionRutaSegundos: duracion,
      tipoServicio: tipoServicio,
    );
  }

  static ({bool confiable, TarifaTrayectoConfianza confianza, String motivo})
      _geoConfiable(
    TarifaTrayectoGeoUbicacion origen,
    TarifaTrayectoGeoUbicacion destino,
  ) {
    if (!_noVacio(origen.provincia) || !_noVacio(destino.provincia)) {
      return (
        confiable: false,
        confianza: TarifaTrayectoConfianza.ninguna,
        motivo:
            'Falta provincia estructurada en origen y/o destino (no se infiere por proximidad)',
      );
    }
    if (!_noVacio(origen.municipio) || !_noVacio(destino.municipio)) {
      return (
        confiable: false,
        confianza: TarifaTrayectoConfianza.ninguna,
        motivo:
            'Falta municipio estructurado en origen y/o destino (no se infiere por proximidad)',
      );
    }
    final pO = _norm(origen.provincia);
    final pD = _norm(destino.provincia);
    if (pO == null || pD == null) {
      return (
        confiable: false,
        confianza: TarifaTrayectoConfianza.ninguna,
        motivo: 'Provincia no normalizable',
      );
    }
    final tieneMunicipio =
        _norm(origen.municipio) != null && _norm(destino.municipio) != null;
    final confianza = tieneMunicipio
        ? TarifaTrayectoConfianza.alta
        : TarifaTrayectoConfianza.media;
    return (
      confiable: true,
      confianza: confianza,
      motivo: 'OK',
    );
  }

  static TarifaTrayectoConfianza _bajarSiFaltaSector(
    TarifaTrayectoConfianza base,
    String? sO,
    String? sD,
  ) {
    if (sO == null || sD == null) {
      return base == TarifaTrayectoConfianza.alta
          ? TarifaTrayectoConfianza.media
          : base;
    }
    return base;
  }

  static TarifaTrayectoGeoFuente _fuenteCombinada(
    TarifaTrayectoGeoUbicacion a,
    TarifaTrayectoGeoUbicacion b,
  ) {
    if (a.fuente == TarifaTrayectoGeoFuente.googleAddressComponents ||
        b.fuente == TarifaTrayectoGeoFuente.googleAddressComponents) {
      return TarifaTrayectoGeoFuente.googleAddressComponents;
    }
    if (a.fuente == TarifaTrayectoGeoFuente.estructurada ||
        b.fuente == TarifaTrayectoGeoFuente.estructurada) {
      return TarifaTrayectoGeoFuente.estructurada;
    }
    return TarifaTrayectoGeoFuente.ninguna;
  }

  static bool _coordsValidas(TarifaTrayectoGeoUbicacion? u) =>
      u != null && u.tieneCoordenadasValidas;

  static bool _noVacio(String? s) => s != null && s.trim().isNotEmpty;

  static String? _norm(String? s) {
    if (s == null) return null;
    var t = s.trim().toLowerCase();
    if (t.isEmpty) return null;
    const map = <String, String>{
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    for (final e in map.entries) {
      t = t.replaceAll(e.key, e.value);
    }
    t = t.replaceAll(RegExp(r'\s+'), ' ');
    return t;
  }

  static double? _distanciaLineaRectaKm(
    TarifaTrayectoGeoUbicacion? a,
    TarifaTrayectoGeoUbicacion? b,
  ) {
    if (a?.lat == null ||
        a?.lon == null ||
        b?.lat == null ||
        b?.lon == null) {
      return null;
    }
    return ZonasPremiumRd.distanciaKmEntre(a!.lat!, a.lon!, b!.lat!, b.lon!);
  }
}