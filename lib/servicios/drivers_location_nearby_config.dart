/// Configuración de consultas `drivers_location` (escala nacional).
abstract final class DriversLocationNearbyConfig {
  DriversLocationNearbyConfig._();

  /// Consultas geohash sin `region` (app conductor antigua).
  /// Desactivar cuando todos los conductores activos publiquen `region`.
  static const bool consultasLegacySinRegion = true;

  /// Frescura máxima para conductores disponibles en el mapa cliente.
  static const Duration maxAgeConductoresDisponibles = Duration(seconds: 90);

  /// Ventana más amplia para el conductor asignado al cliente en curso.
  static const Duration maxAgeConductorAsignado = Duration(minutes: 3);

  /// Radio consulta conductores en mapa cliente (región + geohash).
  static const double radioKmMapaCliente = 120;

  /// Máximo de marcadores en mapa (home + espera asignación).
  static const int maxConductoresMapaCliente = 100;
}
