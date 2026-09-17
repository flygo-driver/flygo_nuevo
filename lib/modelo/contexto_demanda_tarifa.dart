import 'zonas_dificiles_rd.dart';
import 'zonas_premium_rd.dart';

/// Señales del momento de cotización: hora, clima, tráfico y zonas.
class ContextoDemandaTarifa {
  const ContextoDemandaTarifa({
    required this.momentoRd,
    required this.franjaHoraria,
    required this.factorHora,
    required this.factorDistancia,
    required this.lluvia,
    required this.horaPico,
    required this.tapon,
    required this.ratioTrafico,
    this.precipitacionMm,
    this.zonaPremium,
    this.zonaDificil,
    this.aplicaZonaDificil = false,
    this.minutosSinTrafico,
    this.minutosConTrafico,
  });

  final DateTime momentoRd;
  final String franjaHoraria;
  final double factorHora;
  final double factorDistancia;
  final bool lluvia;
  final bool horaPico;
  final bool tapon;
  final double ratioTrafico;
  final double? precipitacionMm;
  final ZonaPremiumRd? zonaPremium;
  final ZonaDificilRd? zonaDificil;
  final bool aplicaZonaDificil;
  final int? minutosSinTrafico;
  final int? minutosConTrafico;

  int get condicionesAdversasActivas {
    var n = 0;
    if (lluvia) n++;
    if (horaPico) n++;
    if (tapon) n++;
    if (aplicaZonaDificil) n++;
    return n;
  }

  bool get diaComplicado => condicionesAdversasActivas >= 2 || lluvia && tapon;
}
