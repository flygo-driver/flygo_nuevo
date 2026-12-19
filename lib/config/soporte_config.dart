/// Canales de soporte operativo RAI Driver (una sola fuente de verdad).
abstract final class SoporteConfig {
  /// E.164 sin '+' para `wa.me/{numero}`.
  static const String soporteWhatsAppE164 = '18293792133';

  static const String soporteTelefonoUri = '+18293792133';

  /// TODO: cambiar a soporte@rai.do cuando el dominio y buzón estén configurados.
  static const String soporteEmail = 'ventasopenask@gmail.com';

  static const String horarioAtencion =
      'L-V 8:00 AM - 8:00 PM, S 9:00 AM - 2:00 PM';

  static const String tiempoRespuesta =
      'Respuesta en menos de 1 hora en horario laboral';

  static String get soporteTelefonoVisible => '+1 829 379 2133';
}