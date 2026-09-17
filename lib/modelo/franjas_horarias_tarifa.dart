/// Franjas horarias RD para tarifa dinámica según demanda del día.
abstract final class FranjasHorariasTarifa {
  FranjasHorariasTarifa._();

  static const Duration offsetRd = Duration(hours: -4);

  static DateTime ahoraRd() => DateTime.now().toUtc().add(offsetRd);

  static DateTime aRd(DateTime momento) => momento.toUtc().add(offsetRd);

  /// Factor multiplicativo según hora del día (1.0 = tarde valle).
  static double factorDesdeMomento(DateTime momentoLocalRd) {
    final mins = momentoLocalRd.hour * 60 + momentoLocalRd.minute;

    // Madrugada 00:00–05:30
    if (mins < 5 * 60 + 30) return 1.14;

    // Mañana temprano 05:30–07:30
    if (mins < 7 * 60 + 30) return 1.06;

    // Pico mañana 07:30–09:00
    if (mins < 9 * 60) return 1.12;

    // Valle 09:00–16:30
    if (mins < 16 * 60 + 30) return 1.0;

    // Pico tarde 16:30–19:30
    if (mins < 19 * 60 + 30) return 1.12;

    // Noche 19:30–23:00
    if (mins < 23 * 60) return 1.08;

    // Nocturno 23:00–24:00
    return 1.16;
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
