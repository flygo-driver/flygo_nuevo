/// Franjas horarias RD para tarifa dinámica según demanda del día.
abstract final class FranjasHorariasTarifa {
  FranjasHorariasTarifa._();

  static const Duration offsetRd = Duration(hours: -4);

  static DateTime ahoraRd() => DateTime.now().toUtc().add(offsetRd);

  static DateTime aRd(DateTime momento) => momento.toUtc().add(offsetRd);

  /// Factor horario legacy (tarifa inteligente). Valle = 1.0 (precio accesible).
  /// El pico fuerte va por [RecargoCondicionesService.esHoraPico] en demanda.
  static double factorDesdeMomento(DateTime momentoLocalRd) {
    final mins = momentoLocalRd.hour * 60 + momentoLocalRd.minute;

    if (mins < 5 * 60 + 30) return 1.20;
    if (mins < 7 * 60 + 30) return 1.0;
    if (mins < 9 * 60) return 1.04;
    if (mins < 16 * 60 + 30) return 1.0;
    if (mins < 19 * 60 + 30) return 1.04;
    if (mins < 23 * 60) return 1.0;
    return 1.12;
  }

  static String etiquetaDesdeMomento(DateTime momentoLocalRd) {
    final mins = momentoLocalRd.hour * 60 + momentoLocalRd.minute;
    if (mins < 5 * 60 + 30) return 'madrugada';
    if (mins < 7 * 60 + 30) return 'manana_temprano';
    if (mins < 9 * 60) return 'pico_manana';
    if (mins < 16 * 60 + 30) return 'valle';
    if (mins < 19 * 60 + 30) return 'pico_tarde';
    if (mins < 23 * 60) return 'noche';
    return 'nocturno';
  }
}
