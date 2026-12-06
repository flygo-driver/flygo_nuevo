import 'package:flutter/material.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';

/// Franja compacta: origen y destino en tarjetas separadas (solo presentación).
class ProgramarViajeResumenRutaCompacto extends StatelessWidget {
  const ProgramarViajeResumenRutaCompacto({
    super.key,
    required this.origen,
    required this.destino,
    required this.distanciaKm,
    required this.textPrimary,
    required this.textMuted,
    required this.accent,
    required this.dividerSoft,
    required this.origenAccent,
    required this.destinoAccent,
    this.mapFloating = false,
    this.fondoClaro = false,
    this.themedBg = const Color(0xFF0A0A0A),
    this.isDark = true,
    this.servicioColor = const Color(0xFF49F18B),
    this.peaje = 0,
    this.idaYVuelta = false,
    this.paradasResumen,
    this.titulo = 'Listo para confirmar',
    this.origenFill,
    this.destinoFill,
    this.origenBorde,
    this.destinoBorde,
  });

  final String origen;
  final String destino;
  final double distanciaKm;
  final Color textPrimary;
  final Color textMuted;
  final Color accent;
  final Color dividerSoft;
  final Color origenAccent;
  final Color destinoAccent;
  final bool mapFloating;
  final bool fondoClaro;
  final Color themedBg;
  final bool isDark;
  final Color servicioColor;
  final double peaje;
  final bool idaYVuelta;
  final String? paradasResumen;
  final String titulo;
  final Color? origenFill;
  final Color? destinoFill;
  final Color? origenBorde;
  final Color? destinoBorde;

  Color _fillOrigen() {
    if (origenFill != null) return origenFill!;
    if (mapFloating) {
      return const Color(0xFF1A1208).withValues(alpha: 0.92);
    }
    return isDark
        ? const Color(0xFF1A1208)
        : const Color(0xFFFFFBEB);
  }

  Color _fillDestino() {
    if (destinoFill != null) return destinoFill!;
    if (mapFloating) {
      return const Color(0xFF1E0B36).withValues(alpha: 0.92);
    }
    return isDark
        ? const Color(0xFF1E0B36)
        : const Color(0xFFFAF5FF);
  }

  Color _bordeOrigen() =>
      origenBorde ?? origenAccent.withValues(alpha: mapFloating ? 0.85 : 0.72);

  Color _bordeDestino() =>
      destinoBorde ?? destinoAccent.withValues(alpha: mapFloating ? 0.75 : 0.58);

  Widget _iconoCaja({
    required Color accent,
    required IconData icono,
  }) {
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.72)),
        color: accent.withValues(alpha: 0.14),
      ),
      child: Icon(icono, color: accent, size: 18),
    );
  }

  Widget _tarjetaPunto({
    required String etiqueta,
    required String direccion,
    required Color accent,
    required Color fill,
    required Color borde,
    required IconData icono,
    bool resplandor = false,
  }) {
    final List<BoxShadow>? sombras = resplandor && isDark
        ? <BoxShadow>[
            BoxShadow(
              color: accent.withValues(alpha: 0.28),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ]
        : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borde,
          width: resplandor ? 1.8 : 1.35,
        ),
        boxShadow: sombras,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _iconoCaja(accent: accent, icono: icono),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  etiqueta,
                  style: TextStyle(
                    color: accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  direccion,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: mapFloating ? Colors.white : textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _conectorTimeline() {
    return Padding(
      padding: const EdgeInsets.only(left: 28, top: 2, bottom: 2),
      child: Row(
        children: [
          Column(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: origenAccent.withValues(alpha: 0.85),
                  shape: BoxShape.circle,
                ),
              ),
              Container(
                width: 2,
                height: 14,
                color: dividerSoft.withValues(alpha: 0.9),
              ),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: destinoAccent.withValues(alpha: 0.85),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          if ((paradasResumen ?? '').trim().isNotEmpty) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                paradasResumen!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.check_circle_rounded, color: accent, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
            if (distanciaKm > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  FormatosMoneda.km(distanciaKm),
                  style: TextStyle(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        _tarjetaPunto(
          etiqueta: 'ORIGEN',
          direccion: origen,
          accent: origenAccent,
          fill: _fillOrigen(),
          borde: _bordeOrigen(),
          icono: Icons.my_location_rounded,
          resplandor: true,
        ),
        _conectorTimeline(),
        const SizedBox(height: 4),
        _tarjetaPunto(
          etiqueta: 'DESTINO',
          direccion: destino,
          accent: destinoAccent,
          fill: _fillDestino(),
          borde: _bordeDestino(),
          icono: Icons.flag_rounded,
          resplandor: true,
        ),
        if (idaYVuelta || peaje > 0) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (idaYVuelta)
                Text(
                  'Ida y vuelta',
                  style: TextStyle(
                    color: accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (peaje > 0)
                Text(
                  'Peaje ${FormatosMoneda.rd(peaje)}',
                  style: TextStyle(color: textMuted, fontSize: 10.5),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
