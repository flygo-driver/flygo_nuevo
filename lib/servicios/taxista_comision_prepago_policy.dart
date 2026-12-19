import 'package:flygo_nuevo/config/plataforma_economia.dart';
import 'package:flygo_nuevo/servicios/comision_prepago_config_service.dart';
import 'package:flygo_nuevo/servicios/taxista_billetera_gira_prepago.dart';
import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';
import 'package:flygo_nuevo/utils/precio_viaje_doc.dart';

/// Cerebro **prepago / comisión / bloqueo operativo** taxista (solo reglas puras).
///
/// Paridad servidor: `functions/src/prepago_comision_viaje.ts` + `bloqueoOperativoPrepago` en `finance.ts`.
/// Contrato: `docs/COMISION_PREPAGO_CONTRATO.md`.
abstract final class TaxistaComisionPrepagoPolicy {
  TaxistaComisionPrepagoPolicy._();

  static const double umbralComisionLegacyBloqueoRd = 500;
  static const double umbralDeudaPoolComisionAdminRd = 500;

  static double comisionPendienteDesdeBilletera(Map<String, dynamic>? data) {
    final v = data?['comisionPendiente'];
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }

  static double saldoPrepagoComisionDesdeBilletera(Map<String, dynamic>? data) {
    final v = data?['saldoPrepagoComisionRd'];
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }

  static double saldoDisponiblePrepagoComisionDesdeBilletera(
    Map<String, dynamic>? data,
  ) =>
      TaxistaBilleteraGiraPrepago.saldoDisponiblePrepagoComisionRd(data);

  static bool primerViajeComisionGratisConsumido(Map<String, dynamic>? data) {
    return data?['primerViajeComisionGratisConsumido'] == true;
  }

  static double get minSaldoPrepagoComisionRd =>
      ComisionPrepagoConfigService.minimoOperativoRd;

  /// Misma regla que `bloqueoOperativoPrepago` en Cloud Functions.
  static bool bloqueoOperativoPorComisionEfectivo(
    Map<String, dynamic>? billeData, {
    double? minimoOperativoRd,
    bool? permitirViajeConPrepagoParcial,
  }) {
    final pend = comisionPendienteDesdeBilletera(billeData);
    if (pend > 1e-6) return true;
    if (!primerViajeComisionGratisConsumido(billeData)) return false;
    final disp = saldoDisponiblePrepagoComisionDesdeBilletera(billeData);
    final partial = permitirViajeConPrepagoParcial ??
        ComisionPrepagoConfigService.permitirViajeConPrepagoParcial;
    if (partial) {
      return disp <= 1e-9;
    }
    final minimo = minimoOperativoRd ?? minSaldoPrepagoComisionRd;
    return disp + 1e-9 < minimo;
  }

  static bool viajeAplicaComisionPrepago(Map<String, dynamic> viajeData) {
    if (viajeData['corporativo'] == true) return false;
    if ((viajeData['recaudoDestino'] ?? '').toString() ==
        'empresa_corporativa') {
      return false;
    }
    if ((viajeData['canalAsignacion'] ?? '').toString() ==
        'corporativo_fijo') {
      return false;
    }
    if (viajeData['exentoBloqueoPrepago'] == true) return false;
    if ((viajeData['categoria'] ?? '').toString().trim().toLowerCase() ==
        'corporativo') {
      return false;
    }
    final String tipo =
        (viajeData['tipoServicio'] ?? 'normal').toString().trim().toLowerCase();
    if (tipo == 'bola_ahorro') return false;
    if (MetodoPagoViaje.viajeRecaudoEnCuentaRai(viajeData)) return false;
    final String? metodo = viajeData['metodoPago']?.toString();
    if (MetodoPagoViaje.esEfectivo(metodo)) return true;
    if (MetodoPagoViaje.esTransferencia(metodo)) return true;
    return (metodo ?? '').trim().isEmpty;
  }

  static double pctComisionDesdeViaje(
    Map<String, dynamic> viajeData,
    double globalPct,
  ) {
    final dynamic raw = viajeData['comisionPorcentaje'];
    if (raw is num && raw.isFinite && raw > 0) {
      final double v = raw.toDouble();
      return v <= 1 ? v * 100 : v;
    }
    return globalPct;
  }

  static double comisionEstimadaRdDesdeViaje(
    Map<String, dynamic> viajeData, {
    double? pctComision,
  }) {
    final double total = totalNominalRdParaComision(viajeData);
    if (total <= 0) return 0;
    final double pct = pctComision ??
        pctComisionDesdeViaje(
          viajeData,
          PlataformaEconomia.comisionViajePorcentaje,
        );
    return double.parse((total * (pct / 100)).toStringAsFixed(2));
  }

  static String? codigoRechazoPrepagoInsuficienteComisionViaje({
    required Map<String, dynamic>? billeData,
    required Map<String, dynamic> viajeData,
    double? pctComision,
  }) {
    if (ComisionPrepagoConfigService.permitirViajeConPrepagoParcial) {
      return null;
    }
    if (!viajeAplicaComisionPrepago(viajeData)) return null;
    final double pend = comisionPendienteDesdeBilletera(billeData);
    final exigeComision15 = viajeEsNegocioAliadoReferido(viajeData);
    if (!exigeComision15 &&
        !primerViajeComisionGratisConsumido(billeData) &&
        pend <= 1e-6) {
      return null;
    }
    final double comision = comisionEstimadaRdDesdeViaje(
      viajeData,
      pctComision: pctComision,
    );
    if (comision <= 1e-6) return null;
    final double disp = saldoDisponiblePrepagoComisionDesdeBilletera(billeData);
    if (disp + 1e-9 >= comision) return null;
    return 'prepago-insuficiente-comision-viaje';
  }

  static double deudaPoolPendienteRdDesdeUsuario(Map<String, dynamic>? usuarioData) {
    final v = usuarioData?['deudaPoolPendienteRd'];
    if (v is num && v.isFinite) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  static bool bloqueoPorDeudaPoolAdminDesdeUsuario(
    Map<String, dynamic>? usuarioData,
  ) {
    return deudaPoolPendienteRdDesdeUsuario(usuarioData) + 1e-9 >=
        umbralDeudaPoolComisionAdminRd;
  }

  static bool puedeOperarPrepagoDesdeSnapshots({
    Map<String, dynamic>? usuarioData,
    Map<String, dynamic>? billeData,
  }) {
    if (usuarioData == null) return false;
    if (usuarioData['bloqueado'] == true) return false;
    if (usuarioData['tienePagoPendiente'] == true) return false;
    if (bloqueoOperativoPorComisionEfectivo(billeData)) return false;
    if (bloqueoPorDeudaPoolAdminDesdeUsuario(usuarioData)) return false;
    return true;
  }

  static bool taxistaSinBloqueoPrepagoOperativo(
    Map<String, dynamic>? uData,
    Map<String, dynamic>? billeData,
  ) {
    if (uData != null && uData['tienePagoPendiente'] == true) return false;
    if (bloqueoOperativoPorComisionEfectivo(billeData)) return false;
    return true;
  }

  /// Canales que pueden levantar bloqueo operativo (documentación / UI admin).
  static const Set<String> canalesDesbloqueoOperativo = <String>{
    'recarga_transfer_verificada_admin',
    'recarga_azul_capturada',
    'prepago_acreditado_cf',
    'admin_regularizar_giras',
    'admin_usuario_desbloqueado',
    'sincronizar_bloqueo_operativo_cf',
  };
}