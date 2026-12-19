import '../modelo/geo_admin_rd.dart';
import '../modelo/tarifa_trayecto_geo.dart';
import '../modelo/zonas_dificiles_rd.dart';
import '../modelo/zonas_premium_rd.dart';
import 'geo_admin_rd_normalizador.dart';
import 'tarifa_trayecto_clasificador.dart';
import 'tarifa_trayecto_geo_parser.dart';

/// Punto único nacional: coordenadas + (opcional) admin → clasificación diagnóstico.
/// No modifica precios; reutiliza premium/difíciles ya usados en tarifas.
abstract final class TarifaTrayectoGeoOrquestador {
  TarifaTrayectoGeoOrquestador._();

  static TarifaTrayectoClasificacion clasificarParaCotizacion({
    required double distanciaRutaKm,
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
    TarifaTrayectoGeoUbicacion? origenEstructurado,
    TarifaTrayectoGeoUbicacion? destinoEstructurado,
    int? duracionRutaSegundos,
    String? tipoServicio,
    String? subtipoTurismo,
    List<double>? tramosKm,
  }) {
    final origen = _fusionar(
      lat: latOrigen,
      lon: lonOrigen,
      admin: origenEstructurado,
    );
    final destino = _fusionar(
      lat: latDestino,
      lon: lonDestino,
      admin: destinoEstructurado,
    );

    final base = TarifaTrayectoClasificador.clasificar(
      origen: origen,
      destino: destino,
      distanciaRutaKm: distanciaRutaKm,
      duracionRutaSegundos: duracionRutaSegundos,
      tipoServicio: tipoServicio,
      tramosKm: tramosKm,
    );

    return _enriquecerNacional(
      base: base,
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
      subtipoTurismo: subtipoTurismo,
    );
  }

  static TarifaTrayectoGeoUbicacion desdePlacemark({
    required String? administrativeArea,
    required String? locality,
    required String? subLocality,
    required String? subAdministrativeArea,
    double? lat,
    double? lon,
  }) {
    return GeoAdminRdNormalizador.normalizarUbicacion(
      TarifaTrayectoGeoParser.desdePlacemarkRd(
        administrativeArea: administrativeArea,
        locality: locality,
        subLocality: subLocality,
        subAdministrativeArea: subAdministrativeArea,
        lat: lat,
        lon: lon,
      ),
    );
  }

  static void anexarDesgloseDiagnostico(
    Map<String, dynamic> desgloseCotizacion,
    TarifaTrayectoClasificacion clasificacion,
  ) {
    desgloseCotizacion['trayectoGeo'] = clasificacion.toDesgloseDiagnostico();
  }

  static TarifaTrayectoGeoUbicacion? _fusionar({
    double? lat,
    double? lon,
    TarifaTrayectoGeoUbicacion? admin,
  }) {
    if (admin != null) {
      return TarifaTrayectoGeoUbicacion(
        provincia: admin.provincia,
        municipio: admin.municipio,
        sector: admin.sector,
        localidad: admin.localidad,
        lat: lat ?? admin.lat,
        lon: lon ?? admin.lon,
        fuente: admin.fuente,
      );
    }
    if (lat == null || lon == null) return null;
    return TarifaTrayectoGeoUbicacion(lat: lat, lon: lon);
  }

  static TarifaTrayectoClasificacion _enriquecerNacional({
    required TarifaTrayectoClasificacion base,
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
    String? subtipoTurismo,
  }) {
    final dentroO = latOrigen != null &&
        lonOrigen != null &&
        GeoAdminRd.coordenadasEnTerritorio(lat: latOrigen, lon: lonOrigen);
    final dentroD = latDestino != null &&
        lonDestino != null &&
        GeoAdminRd.coordenadasEnTerritorio(lat: latDestino, lon: lonDestino);
    final bool? dentroRd = (latOrigen == null && latDestino == null)
        ? null
        : (dentroO && dentroD);

    final cO = base.origen != null
        ? GeoAdminRdNormalizador.canonicalCodigoProvincia(base.origen!.provincia)
        : null;
    final cD = base.destino != null
        ? GeoAdminRdNormalizador.canonicalCodigoProvincia(base.destino!.provincia)
        : null;
    String? metro;
    if (cO != null &&
        cD != null &&
        GeoAdminRd.esProvinciaMetroSantoDomingo(cO) &&
        GeoAdminRd.esProvinciaMetroSantoDomingo(cD)) {
      metro = 'metro_santo_domingo';
    }

    final premium = ZonasPremiumRd.zonaEnTrayecto(
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
      subtipoTurismo: subtipoTurismo,
    );
    final dificil = ZonasDificilesRd.zonaEnTrayecto(
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
    );

    return TarifaTrayectoClasificacion(
      tipoTrayecto: base.tipoTrayecto,
      interurbanoLargo: base.interurbanoLargo,
      distanciaRutaKm: base.distanciaRutaKm,
      umbralInterurbanoKm: base.umbralInterurbanoKm,
      confianza: base.confianza,
      motivo: base.motivo,
      fuenteGeo: base.fuenteGeo,
      origen: base.origen,
      destino: base.destino,
      distanciaLineaRectaKm: base.distanciaLineaRectaKm,
      duracionRutaSegundos: base.duracionRutaSegundos,
      tipoServicio: base.tipoServicio,
      dentroRepublicaDominicana: dentroRd,
      granAreaMetropolitana: metro,
      zonaPremiumId: premium?.id,
      zonaDificilId: dificil?.id,
      codigoProvinciaOrigen: cO,
      codigoProvinciaDestino: cD,
    );
  }
}