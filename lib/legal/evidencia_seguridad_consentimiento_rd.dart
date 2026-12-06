/// Texto de consentimiento (Ley 172-13 RD) — evidencia de seguridad en viaje.
abstract final class EvidenciaSeguridadConsentimientoRd {
  EvidenciaSeguridadConsentimientoRd._();

  static const String titulo = 'Grabación de evidencia';

  static const String cuerpo =
      'Autorizo a RAI a recibir un video corto (máximo 10 segundos) tomado '
      'desde mi dispositivo con fines de seguridad y soporte.\n\n'
      'Entiendo que el archivo se almacenará de forma segura, será revisado '
      'solo por personal autorizado de RAI y se eliminará automáticamente del '
      'servidor a los 30 días, conforme a la Ley 172-13 sobre protección de '
      'datos personales.\n\n'
      'La grabación es voluntaria y no reemplaza denuncias ante las autoridades '
      'cuando corresponda.';
}
