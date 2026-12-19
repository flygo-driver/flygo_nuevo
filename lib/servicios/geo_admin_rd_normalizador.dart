import '../modelo/geo_admin_rd.dart';
import '../modelo/tarifa_trayecto_geo.dart';

/// Normaliza textos de provincia/municipio devueltos por Google o geocoding RD.
abstract final class GeoAdminRdNormalizador {
  GeoAdminRdNormalizador._();

  static String? canonicalCodigoProvincia(String? raw) {
    final n = _normTexto(raw);
    if (n == null) return null;
    for (final p in GeoAdminRd.provincias) {
      if (_normTexto(p.nombreOficial) == n) return p.codigo;
      for (final a in p.alias) {
        if (_normTexto(a) == n) return p.codigo;
      }
      if (_normTexto(p.codigo.replaceAll('_', ' ')) == n) return p.codigo;
    }
  }

  static String? nombreOficialDesdeCodigo(String? codigo) {
    if (codigo == null || codigo.isEmpty) return null;
    for (final p in GeoAdminRd.provincias) {
      if (p.codigo == codigo) return p.nombreOficial;
    }
    return null;
  }

  static TarifaTrayectoGeoUbicacion normalizarUbicacion(
    TarifaTrayectoGeoUbicacion u,
  ) {
    final cod = canonicalCodigoProvincia(u.provincia);
    final provOficial = cod != null ? nombreOficialDesdeCodigo(cod) : u.provincia;
    final municipio = _normalizarMunicipioComun(u.municipio, cod);
    return TarifaTrayectoGeoUbicacion(
      provincia: provOficial?.trim(),
      municipio: municipio?.trim(),
      sector: u.sector?.trim(),
      localidad: u.localidad?.trim(),
      lat: u.lat,
      lon: u.lon,
      fuente: u.fuente,
    );
  }

  /// Alias frecuentes en Google RD (sin inferir por coordenadas).
  static String? _normalizarMunicipioComun(String? raw, String? codProv) {
    final n = _normTexto(raw);
    if (n == null) return raw?.trim();
    const comunes = <String, String>{
      'santo domingo este': 'Santo Domingo Este',
      'santo domingo oeste': 'Santo Domingo Oeste',
      'santo domingo norte': 'Santo Domingo Norte',
      'santiago de los caballeros': 'Santiago de los Caballeros',
      'higuey': 'Higüey',
      'la romana': 'La Romana',
      'san cristobal': 'San Cristóbal',
      'boca chica': 'Boca Chica',
      'punta cana': 'Punta Cana',
      'veron': 'Verón',
      'las terrenas': 'Las Terrenas',
    };
    for (final e in comunes.entries) {
      if (e.key == n) return e.value;
    }
    if (codProv == 'distrito_nacional' && n == 'distrito nacional') {
      return 'Distrito Nacional';
    }
    return raw?.trim();
  }

  static String? _normTexto(String? s) {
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
}