/// Cuenta corporativa RAI (Open ASK Service SRL) — recargas prepago y recaudo.
/// Fuente única empresa: depósitos taxista, bloqueo, factura recaudo, Mis pagos.
/// Los datos bancarios **del conductor** (transferencias de pasajeros) viven en
/// `usuarios/{uid}` vía [ConfiguracionBancaria], no aquí.
class RecargaBancariaConfig {
  RecargaBancariaConfig._();

  static const String titular = 'Open ASK Service SRL';
  static const String nombreLegal = titular;
  static const String banco = 'Banco Popular';
  static const String tipoCuenta = 'Cuenta Corriente';
  static const String numeroCuenta = '816104582';
  static const String rnc = '1320-11767';

  /// Dirección permanente del comercio (requisito AZUL / recibo).
  static const String direccionLinea1 = 'Calle 23 Este No. 39, Ensanche Luperón';
  static const String direccionLinea2 = 'Santo Domingo, Distrito Nacional';
  static const String pais = 'República Dominicana';

  static String get direccionCompleta =>
      '$direccionLinea1\n$direccionLinea2\n$pais';

  static String get direccionUnaLinea =>
      '$direccionLinea1, $direccionLinea2, $pais';

  static const String notaRecarga =
      'Depósito a Open ASK Service SRL (RAI). Cuenta corriente Banco Popular. '
      'En concepto de la transferencia pegue la referencia RAI-R-… que genera la app '
      'en Mis pagos (una por solicitud).';

  /// Resumen corto para UI de giras / reservas cliente.
  static const String resumenCuentaCliente =
      'Open ASK Service SRL · Banco Popular · Cuenta Corriente · $numeroCuenta';

  /// Mapa para `app_config/pagos` en Firestore (admin / seed).
  static Map<String, dynamic> toFirestoreMap() => {
        'banco_nombre': banco,
        'tipo_cuenta': tipoCuenta,
        'numero_cuenta': numeroCuenta,
        'titular': titular,
        'rnc': rnc,
        'alias': '',
        'nota': notaRecarga,
        'qr_url': '',
        'whatsapp_soporte': '',
      };
}
