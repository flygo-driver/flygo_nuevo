/// Mensajes comprensibles para errores técnicos de Pronesoft/DGII en la app.
class FiscalErrorMensajeUsuario {
  FiscalErrorMensajeUsuario._();

  /// [tecnico] suele venir de `fiscalV2ErrorMensaje` en Firestore o la callable.
  /// Para SnackBar (el detalle largo va en el bloque DGII de la factura).
  static String _sinPrefijoError(String tecnico) {
    String t = tecnico.trim();
    const String prefijo = 'Error:';
    if (t.startsWith(prefijo)) {
      t = t.substring(prefijo.length).trim();
    }
    return t;
  }

  static String resumenSnack(String tecnico) {
    final String bajo = _sinPrefijoError(tecnico).toLowerCase();
    if (bajo.contains('oauth') && bajo.contains('500')) {
      return 'Pronesoft OAuth error 500. Revise CLIENT_SECRET y bloque DGII.';
    }
    if (bajo.contains('oauth') && bajo.contains('503')) {
      return 'Pronesoft no disponible (503). Detalle en el bloque DGII.';
    }
    if (bajo.contains('503')) {
      return 'Servicio de timbre no disponible. Detalle abajo.';
    }
    if (bajo.contains('oauth') &&
        (bajo.contains('401') || bajo.contains('403'))) {
      return 'Credenciales Pronesoft rechazadas. Detalle en el bloque DGII.';
    }
    final corto = desdeTecnico(tecnico);
    if (corto.length <= 120) return corto;
    return '${corto.substring(0, 117)}…';
  }

  static String desdeTecnico(String tecnico) {
    final String raw = _sinPrefijoError(tecnico);
    if (raw.isEmpty) {
      return 'No se pudo emitir el comprobante. Reintente en unos minutos.';
    }
    final String bajo = raw.toLowerCase();

    if (bajo.contains('site not available') ||
        bajo.contains('<!doctype') ||
        bajo.contains('url base incorrecta')) {
      return 'La URL de Pronesoft configurada en el servidor no es la API correcta '
          '(responde una página «Site not available»). '
          'Soporte RAI debe corregir el secreto PRONESOFT_API_BASE con el enlace exacto que envió Pronesoft. '
          'No es un error de Consumo/Crédito ni del RNC en la app.';
    }
    if (bajo.contains('oauth') && bajo.contains('500')) {
      return 'Pronesoft respondió error 500 en el login OAuth («error interno del servidor»). '
          'La app ya llega a Pronesoft: revise que PRONESOFT_CLIENT_SECRET corresponda al mismo '
          'CLIENT_ID (app_live_…), que la app esté activada en su portal y contacte soporte Pronesoft '
          'con este mensaje si persiste.';
    }
    if (bajo.contains('oauth') && bajo.contains('503')) {
      return 'Pronesoft no respondió al login OAuth (503). Suele ser URL base incorrecta, '
          'servicio en mantenimiento o credenciales de prueba aún no activas. '
          'Revise PRONESOFT_API_BASE, CLIENT_ID y CLIENT_SECRET en Firebase.';
    }
    if (bajo.contains('ecf') && bajo.contains('503')) {
      return 'Pronesoft no está disponible en este momento (503). Reintente en unos minutos.';
    }
    if (bajo.contains('oauth') &&
        (bajo.contains('401') ||
            bajo.contains('403') ||
            bajo.contains('invalid_client'))) {
      return 'Credenciales Pronesoft rechazadas en el servidor. Contacte soporte RAI '
          '(revisión de PRONESOFT_CLIENT_ID y PRONESOFT_CLIENT_SECRET).';
    }
    if (bajo.contains('faltan pronesoft_client')) {
      return 'La emisión fiscal no está configurada en producción (faltan secretos Pronesoft). '
          'Contacte soporte RAI.';
    }
    if (raw.length > 280) {
      return '${raw.substring(0, 277)}…';
    }
    return raw;
  }
}