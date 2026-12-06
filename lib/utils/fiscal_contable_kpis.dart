import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';

/// KPIs ejecutivos ADN (solo lectura de datos Firestore; no altera viajes).
class FiscalContableResumen {
  const FiscalContableResumen({
    required this.gmvViajes,
    required this.ingresoRealBase,
    required this.itbisFacturado,
    required this.baseNotasCredito,
    required this.itbisNotasCredito,
    required this.comisionAzulEstimada,
    required this.retencionItbis2PctTarjeta,
    required this.itbisGastos606,
    required this.gastosOperativosBase,
    required this.saldoApartarDgii,
    required this.gananciaNetaOperativa,
    required this.viajesFacturados,
    required this.viajesCompletados,
  });

  final double gmvViajes;
  final double ingresoRealBase;
  final double itbisFacturado;
  final double baseNotasCredito;
  final double itbisNotasCredito;
  final double comisionAzulEstimada;
  final double retencionItbis2PctTarjeta;
  final double itbisGastos606;
  final double gastosOperativosBase;
  final double saldoApartarDgii;
  final double gananciaNetaOperativa;
  final int viajesFacturados;
  final int viajesCompletados;

  static const double pctItbis = 0.18;
  static const double pctAzul = 0.035;
  static const double pctRetencionItbisTarjeta = 0.02;

  /// KPIs de pasarela: conciliar a fin de mes con el estado de cuenta AZUL.
  static const String leyendaEstimadoValidarExtractoAzul =
      'Estimado (validar con extracto AZUL)';
  static const double feeMinTarjeta = 15;
  static const double pctFeeTarjeta = 0.045;

  static double _n(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse('$v') ?? 0;
  }

  static double _itbis(double base) =>
      double.parse((base * pctItbis).toStringAsFixed(2));

  static double _precioViaje(Map<String, dynamic> d) {
    final p = _n(d['precio']);
    if (p > 0) return p;
    final c = _n(d['precio_cents']);
    if (c > 0) return c / 100;
    return _n(d['tarifaBase']);
  }

  static double _totalCobroTarjetaEstimado(double tarifaBase) {
    final fee =
        (tarifaBase * pctFeeTarjeta) < feeMinTarjeta ? feeMinTarjeta : tarifaBase * pctFeeTarjeta;
    return double.parse((tarifaBase + fee).toStringAsFixed(2));
  }

  static FiscalContableResumen calcular({
    required List<Map<String, dynamic>> viajesFiscalMes,
    required List<Map<String, dynamic>> viajesCompletadosMes,
    required List<Map<String, dynamic>> gastosMes,
  }) {
    double gmv = 0;
    for (final Map<String, dynamic> v in viajesCompletadosMes) {
      gmv += _precioViaje(v);
    }

    double baseFact = 0;
    double itbisFact = 0;
    double baseNc = 0;
    double itbisNc = 0;
    double comisionAzul = 0;
    double itbisTarjetaParaRet = 0;

    for (final Map<String, dynamic> d in viajesFiscalMes) {
      final base = _n(d['fiscalV2ComisionApp']);
      var itbis = _n(d['fiscalV2Itbis']);
      if (itbis <= 0 && base > 0) itbis = _itbis(base);
      final bool tieneNc =
          (d['notaCreditoEncf'] ?? '').toString().trim().isNotEmpty;
      if (tieneNc) {
        baseNc += base;
        itbisNc += itbis;
      } else {
        baseFact += base;
        itbisFact += itbis;
      }
      final String? mp = d['metodoPago']?.toString();
      if (MetodoPagoViaje.esTarjeta(mp)) {
        final tarifa = _precioViaje(d);
        final totalPasajero = _totalCobroTarjetaEstimado(tarifa);
        comisionAzul += totalPasajero * pctAzul;
        itbisTarjetaParaRet += itbis;
      }
    }

    double gastosBase = 0;
    double gastosItbis = 0;
    for (final Map<String, dynamic> g in gastosMes) {
      gastosBase += _n(g['montoSinItbis']);
      gastosItbis += _n(g['itbisPagado']);
    }

    final retencion2 =
        double.parse((itbisTarjetaParaRet * pctRetencionItbisTarjeta).toStringAsFixed(2));
    final ingresoReal =
        double.parse((baseFact - baseNc).toStringAsFixed(2));
    final saldoDgii = double.parse(
      (itbisFact - itbisNc - retencion2 - gastosItbis).toStringAsFixed(2),
    );
    final ganancia = double.parse(
      (ingresoReal - comisionAzul - gastosBase).toStringAsFixed(2),
    );

    return FiscalContableResumen(
      gmvViajes: double.parse(gmv.toStringAsFixed(2)),
      ingresoRealBase: ingresoReal,
      itbisFacturado: double.parse(itbisFact.toStringAsFixed(2)),
      baseNotasCredito: double.parse(baseNc.toStringAsFixed(2)),
      itbisNotasCredito: double.parse(itbisNc.toStringAsFixed(2)),
      comisionAzulEstimada: double.parse(comisionAzul.toStringAsFixed(2)),
      retencionItbis2PctTarjeta: retencion2,
      itbisGastos606: double.parse(gastosItbis.toStringAsFixed(2)),
      gastosOperativosBase: double.parse(gastosBase.toStringAsFixed(2)),
      saldoApartarDgii: saldoDgii,
      gananciaNetaOperativa: ganancia,
      viajesFacturados: viajesFiscalMes.length,
      viajesCompletados: viajesCompletadosMes.length,
    );
  }

  String resumenWhatsApp(String periodoLabel) {
    return '''
📊 *RAI DRIVER · Cierre fiscal $periodoLabel*
OPEN ASK SERVICE S.R.L.

🚕 GMV viajes (informativo): RD\$${gmvViajes.toStringAsFixed(2)}
💼 Ingreso real RAI (base − NC): RD\$${ingresoRealBase.toStringAsFixed(2)}
🧾 ITBIS facturado 18%: RD\$${itbisFacturado.toStringAsFixed(2)}
↩️ NC E34 (base / ITBIS): RD\$${baseNotasCredito.toStringAsFixed(2)} / RD\$${itbisNotasCredito.toStringAsFixed(2)}
💳 Comisión AZUL (~3.5%): RD\$${comisionAzulEstimada.toStringAsFixed(2)}
   _${leyendaEstimadoValidarExtractoAzul}_
📌 Retención ITBIS 2% tarjetas (Norma 08-04): RD\$${retencionItbis2PctTarjeta.toStringAsFixed(2)}
   _${leyendaEstimadoValidarExtractoAzul}_
📥 ITBIS gastos 606: RD\$${itbisGastos606.toStringAsFixed(2)}

🏛️ *Saldo a apartar DGII*: RD\$${saldoApartarDgii.toStringAsFixed(2)}
✅ *Ganancia neta operativa RAI*: RD\$${gananciaNetaOperativa.toStringAsFixed(2)}

Viajes completados: $viajesCompletados · e-CF emitidos: $viajesFacturados
''';
  }
}