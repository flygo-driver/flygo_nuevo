import 'package:flutter/material.dart';

import 'package:flygo_nuevo/design_system/rai_ds_colors.dart';
import 'package:flygo_nuevo/servicios/custom_theme_service.dart';
import 'package:flygo_nuevo/utils/trip_publish_windows.dart';
import 'package:flygo_nuevo/widgets/rai_header_logo.dart';

/// Legado: otros módulos no usan estos gradientes planos; mantenidos por si se referencian.
const Color kRaiEvidenciaAmarillo = Color(0xFFFFB300);
const Color kRaiEvidenciaAmarilloInk = Color(0xFF1A1200);

const Color _kPickerPureWhite = Color(0xFFFFFFFF);
const Color _kPickerProgramadoAccent = Color(0xFF38BDF8);

const List<Shadow> _kPickerTextLiftShadow = [
  Shadow(
    color: Color(0xCC000000),
    blurRadius: 8,
    offset: Offset(0, 1.5),
  ),
];

const List<Shadow> _kPickerGreenTextShadow = [
  Shadow(
    color: Color(0xD9003D20),
    blurRadius: 10,
    offset: Offset(0, 1.5),
  ),
  Shadow(
    color: Color(0x99000000),
    blurRadius: 4,
    offset: Offset(0, 1),
  ),
];

List<BoxShadow> _pickerElevatedShadows({
  required bool dark,
  Color? accent,
  bool primary = false,
}) {
  return [
    BoxShadow(
      color: Colors.black.withValues(alpha: dark ? 0.82 : 0.22),
      blurRadius: primary ? 14 : 12,
      spreadRadius: -2,
      offset: const Offset(0, 6),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: dark ? 0.55 : 0.20),
      blurRadius: primary ? 28 : 24,
      spreadRadius: -6,
      offset: const Offset(0, 14),
    ),
    if (accent != null)
      BoxShadow(
        color: accent.withValues(alpha: dark ? 0.22 : 0.12),
        blurRadius: 20,
        spreadRadius: -8,
        offset: const Offset(0, 10),
      ),
    if (primary)
      BoxShadow(
        color: const Color(0xFF00E676).withValues(alpha: dark ? 0.45 : 0.26),
        blurRadius: 32,
        spreadRadius: -10,
        offset: const Offset(0, 14),
      ),
    BoxShadow(
      color: Colors.white.withValues(alpha: dark ? 0.12 : 0.18),
      blurRadius: 6,
      spreadRadius: -4,
      offset: const Offset(0, -3),
    ),
  ];
}

BoxDecoration _pickerAhoraDecoration({required bool dark}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(20),
    gradient: const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFF7DFFBA),
        Color(0xFF00E676),
        Color(0xFF006B35),
      ],
      stops: [0.0, 0.42, 1.0],
    ),
    boxShadow: _pickerElevatedShadows(
      dark: dark,
      primary: true,
      accent: const Color(0xFF00E676),
    ),
  );
}

BoxDecoration _pickerSecondaryDecoration({
  required bool dark,
  required Color card,
  required Color accent,
  bool blueLume = false,
}) {
  const Color surface = Color(0xFF050608);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(18),
    color: dark ? surface : card,
    gradient: dark
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(surface, accent, blueLume ? 0.14 : 0.04)!,
              surface,
              const Color(0xFF020203),
            ],
            stops: const [0.0, 0.48, 1.0],
          )
        : null,
    border: blueLume && dark
        ? Border.all(color: accent.withValues(alpha: 0.35), width: 1.2)
        : null,
    boxShadow: [
      ..._pickerElevatedShadows(dark: dark, accent: accent),
      if (blueLume && dark)
        BoxShadow(
          color: accent.withValues(alpha: 0.32),
          blurRadius: 28,
          spreadRadius: -6,
          offset: const Offset(0, 10),
        ),
    ],
  );
}

class _PickerRaisedBevelOverlay extends StatelessWidget {
  const _PickerRaisedBevelOverlay({
    required this.borderRadius,
    this.accent,
    this.prominent = false,
  });

  final double borderRadius;
  final Color? accent;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final double w = prominent ? 5.0 : 2.6;
    final Color top = Colors.white.withValues(alpha: prominent ? 0.88 : 0.42);
    final Color accentLine =
        (accent ?? Colors.white).withValues(alpha: prominent ? 0.48 : 0.24);
    final Radius r = Radius.circular(borderRadius);

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: 6,
            right: 6,
            top: 0,
            height: prominent ? 6 : 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(top: r),
                color: prominent
                    ? Colors.white.withValues(alpha: 0.42)
                    : Colors.white.withValues(alpha: 0.22),
              ),
            ),
          ),
          Positioned(
            left: 2,
            right: 2,
            top: 0,
            height: borderRadius * 1.35,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(top: r),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: prominent ? 0.26 : 0.16),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: borderRadius * 1.1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(bottom: r),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: prominent ? 0.42 : 0.30),
                  ],
                ),
              ),
            ),
          ),
          // Sin Border multi-color + borderRadius (assert de Flutter en paint).
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: top.withValues(alpha: prominent ? 0.55 : 0.35),
                width: w * 0.85,
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: accentLine, width: 1),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta 3D alineada al inicio cliente (`_HomePremiumActionCard`).
class _PickerPremiumActionCard extends StatefulWidget {
  const _PickerPremiumActionCard({
    required this.icon,
    required this.titulo,
    required this.subtitulo,
    required this.accent,
    required this.dark,
    required this.card,
    required this.onTap,
    this.primary = false,
    this.highImpact = false,
    this.blueLume = false,
  });

  final IconData icon;
  final String titulo;
  final String subtitulo;
  final Color accent;
  final bool dark;
  final Color card;
  final VoidCallback? onTap;
  final bool primary;
  final bool highImpact;
  final bool blueLume;

  @override
  State<_PickerPremiumActionCard> createState() =>
      _PickerPremiumActionCardState();
}

class _PickerPremiumActionCardState extends State<_PickerPremiumActionCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool primary = widget.primary;
    final double radius = primary ? 20.0 : 18.0;
    final BoxDecoration deco = primary
        ? _pickerAhoraDecoration(dark: widget.dark)
        : _pickerSecondaryDecoration(
            dark: widget.dark,
            card: widget.card,
            accent: widget.accent,
            blueLume: widget.blueLume,
          );
    final double liftIdle = widget.highImpact ? -7.0 : -3.5;
    final bool filledGreen = primary;
    final Color titleColor = filledGreen
        ? _kPickerPureWhite
        : (widget.dark ? _kPickerPureWhite : CustomThemeService.textOn(widget.card));
    final Color subtitleColor = filledGreen
        ? _kPickerPureWhite
        : (widget.dark
            ? _kPickerPureWhite
            : CustomThemeService.textMutedOn(widget.card));
    final Color trailColor = filledGreen
        ? _kPickerPureWhite
        : (widget.dark ? _kPickerPureWhite : subtitleColor);
    final List<Shadow>? titleShadows = filledGreen
        ? _kPickerGreenTextShadow
        : (widget.dark ? _kPickerTextLiftShadow : null);
    final List<Shadow>? subtitleShadows = titleShadows;

    final Widget body = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, _pressed ? 3.0 : liftIdle, 0),
      child: AnimatedScale(
        scale: _pressed ? 0.984 : (widget.highImpact ? 1.01 : 1.0),
        duration: const Duration(milliseconds: 85),
        curve: Curves.easeOut,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            borderRadius: BorderRadius.circular(radius),
            splashColor: widget.accent.withValues(alpha: 0.12),
            highlightColor: widget.accent.withValues(alpha: 0.06),
            child: Ink(
              decoration: deco,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _PickerRaisedBevelOverlay(
                      borderRadius: radius,
                      accent: filledGreen
                          ? const Color(0xFFC8FFD8)
                          : widget.accent,
                      prominent: true,
                    ),
                  ),
                  if (filledGreen)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(radius),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.08),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.32],
                            ),
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: primary
                          ? (widget.highImpact ? 18 : 15)
                          : (widget.highImpact ? 15 : 13),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: primary
                              ? (widget.highImpact ? 56 : 52)
                              : (widget.highImpact ? 50 : 48),
                          height: primary
                              ? (widget.highImpact ? 56 : 52)
                              : (widget.highImpact ? 50 : 48),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: filledGreen
                                ? const Color(0xFF0A5C32)
                                : widget.accent.withValues(
                                    alpha: widget.dark ? 0.18 : 0.10,
                                  ),
                            border: Border.all(
                              color: filledGreen
                                  ? _kPickerPureWhite.withValues(alpha: 0.55)
                                  : widget.accent.withValues(alpha: 0.40),
                              width: filledGreen ? 1.6 : 1.0,
                            ),
                            boxShadow: filledGreen
                                ? [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.35),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : [
                                    BoxShadow(
                                      color:
                                          widget.accent.withValues(alpha: 0.28),
                                      blurRadius: 12,
                                      spreadRadius: -2,
                                    ),
                                  ],
                          ),
                          child: Icon(
                            widget.icon,
                            color: filledGreen ? _kPickerPureWhite : widget.accent,
                            size: primary ? 28 : 25,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.titulo,
                                style: TextStyle(
                                  color: titleColor,
                                  fontSize: primary
                                      ? (widget.highImpact ? 18.5 : 17.5)
                                      : (widget.highImpact ? 17 : 16.5),
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.2,
                                  shadows: titleShadows,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                widget.subtitulo,
                                style: TextStyle(
                                  color: subtitleColor,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  height: 1.25,
                                  shadows: subtitleShadows,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: filledGreen
                                ? const Color(0xFF0A5C32)
                                : Colors.white.withValues(alpha: 0.06),
                            border: Border.all(
                              color: filledGreen
                                  ? _kPickerPureWhite.withValues(alpha: 0.50)
                                  : Colors.white.withValues(alpha: 0.12),
                              width: 1.4,
                            ),
                          ),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            color: trailColor,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (!widget.highImpact) return body;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(primary ? 22 : 20),
        boxShadow: [
          BoxShadow(
            color: widget.accent.withValues(alpha: primary ? 0.50 : 0.38),
            blurRadius: primary ? 40 : 30,
            spreadRadius: primary ? -2 : -4,
            offset: const Offset(0, 14),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.65),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: body,
    );
  }
}

class _PickerSectionLabel extends StatelessWidget {
  const _PickerSectionLabel({
    required this.text,
    required this.accent,
  });

  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(99),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.55),
                blurRadius: 8,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.85,
            ),
          ),
        ),
      ],
    );
  }
}

class _PickerSeguridadHero extends StatelessWidget {
  const _PickerSeguridadHero({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.iconBg,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final Color iconBg;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.22),
            const Color(0xFF0A0B0E),
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
            spreadRadius: -4,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withValues(alpha: 0.55)),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: _kPickerPureWhite, size: 22),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                color: _kPickerPureWhite,
                fontSize: 13,
                fontWeight: FontWeight.w900,
                height: 1.2,
                letterSpacing: -0.15,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickerSeguridadSuite extends StatelessWidget {
  const _PickerSeguridadSuite({required this.accent});

  final Color accent;

  static const Color _emergencia = Color(0xFFFF4D6D);
  static const Color _emergenciaBg = Color(0xFF8B1530);

  @override
  Widget build(BuildContext context) {
  return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PickerSectionLabel(
          text: 'PROTECCIÓN RAI EN TU VIAJE',
          accent: accent,
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Expanded(
              child: _PickerSeguridadHero(
                icon: Icons.health_and_safety_rounded,
                title: 'Escudo de emergencia',
                subtitle: 'Alerta y soporte ante incidentes',
                accent: _emergencia,
                iconBg: _emergenciaBg,
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: _PickerSeguridadHero(
                icon: Icons.videocam_rounded,
                title: 'Grabar 10 s',
                subtitle: 'Evidencia de seguridad al viajar',
                accent: kRaiEvidenciaAmarillo,
                iconBg: Color(0xFF7A5A00),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _PickerTrustStrip(accent: accent),
      ],
    );
  }
}

class _PickerAmbientBackdrop extends StatelessWidget {
  const _PickerAmbientBackdrop({required this.accent, required this.child});

  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: -40,
          right: -30,
          child: IgnorePointer(
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.22),
                    blurRadius: 90,
                    spreadRadius: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 120,
          left: -50,
          child: IgnorePointer(
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: _kPickerProgramadoAccent.withValues(alpha: 0.16),
                    blurRadius: 70,
                    spreadRadius: 10,
                  ),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _PickerEnterpriseHeader extends StatelessWidget {
  const _PickerEnterpriseHeader({
    required this.accent,
    required this.onDark,
  });

  final Color accent;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final Color handle = onDark
        ? accent.withValues(alpha: 0.45)
        : Colors.black.withValues(alpha: 0.18);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: handle,
              borderRadius: BorderRadius.circular(99),
              boxShadow: onDark
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.35),
                        blurRadius: 8,
                        spreadRadius: -2,
                      ),
                    ]
                  : null,
            ),
          ),
          const SizedBox(height: 14),
          const RaiHeaderLogo(height: 34),
          const SizedBox(height: 10),
          Text(
            'PASO 1 · TIPO DE SOLICITUD',
            style: TextStyle(
              color: onDark
                  ? accent.withValues(alpha: 0.88)
                  : accent.withValues(alpha: 0.95),
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.35,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerPolicyNote extends StatelessWidget {
  const _PickerPolicyNote({
    required this.icon,
    required this.text,
    required this.accent,
  });

  final IconData icon;
  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: accent.withValues(alpha: 0.95)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickerTrustStrip extends StatelessWidget {
  const _PickerTrustStrip({required this.accent});

  final Color accent;

  static const List<({IconData icon, String label})> _items =
      <({IconData icon, String label})>[
    (icon: Icons.map_outlined, label: 'Mapa en vivo'),
    (icon: Icons.verified_user_outlined, label: 'PIN único'),
    (icon: Icons.forum_outlined, label: 'Chat directo'),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: _items.map((({IconData icon, String label}) e) {
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(e.icon, size: 17, color: accent.withValues(alpha: 0.95)),
                    const SizedBox(height: 5),
                    Text(
                      e.label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.80),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _PickerContentPanel extends StatelessWidget {
  const _PickerContentPanel({
    required this.child,
    required this.onDark,
  });

  final Widget child;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    if (!onDark) {
      return child;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.06),
            const Color(0xFF0C0D10),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 24,
            offset: const Offset(0, 12),
            spreadRadius: -8,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        child: child,
      ),
    );
  }
}

/// Selector visual «Ahora» / «Programado» (diseño tarjetas RAI).
class RaiTipoViajePicker extends StatelessWidget {
  const RaiTipoViajePicker({
    super.key,
    this.titulo = '¿Qué tipo de viaje quieres?',
    this.subtitulo,
    this.onElegirAhora,
    this.onElegirProgramado,
    this.pantallaCompleta = false,
  });

  final String titulo;
  final String? subtitulo;
  final VoidCallback? onElegirAhora;
  final VoidCallback? onElegirProgramado;
  final bool pantallaCompleta;

  /// `false` = ahora, `true` = programado, `null` = cancelado.
  static Future<bool?> mostrar(
    BuildContext context, {
    String titulo = '¿Qué tipo de viaje quieres?',
    String? subtitulo,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: false,
      enableDrag: true,
      isDismissible: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.94),
      builder: (ctx) {
        final double h = MediaQuery.sizeOf(ctx).height;
        return SizedBox(
          height: h,
          child: RaiTipoViajePicker(
            titulo: titulo,
            subtitulo: subtitulo,
            pantallaCompleta: true,
            onElegirAhora: () => Navigator.pop(ctx, false),
            onElegirProgramado: () => Navigator.pop(ctx, true),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color scaffold = Theme.of(context).scaffoldBackgroundColor;
    final bool oscuro =
        ThemeData.estimateBrightnessForColor(scaffold) == Brightness.dark;
    final Color card = CustomThemeService.cardOn(scaffold);
    final Color text = CustomThemeService.textOn(scaffold);
    final Color muted = CustomThemeService.textMutedOn(scaffold);
    final Color border = CustomThemeService.borderOn(card);
    final Color accentGreen =
        oscuro ? RaiDsColors.neon : const Color(0xFF16A34A);

    final Color tituloColor = pantallaCompleta ? Colors.white : text;
    final Color subtituloColor =
        pantallaCompleta ? Colors.white70 : muted;
    final Color fondo =
        pantallaCompleta ? const Color(0xFF0A0A0A) : card;
    final bool darkUi = pantallaCompleta || oscuro;
    final int leadMin = TripPublishWindows.poolLeadMinutesProgramado;
    final String programadoPolicy =
        'Los conductores verán tu reserva unos $leadMin minutos antes de la hora de recogida.';

    final Widget opciones = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          titulo,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: tituloColor,
            fontSize: pantallaCompleta ? 22 : 20,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
            height: 1.15,
          ),
        ),
        if (subtitulo != null && subtitulo!.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            subtitulo!,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: subtituloColor,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              height: 1.35,
            ),
          ),
        ] else ...[
          const SizedBox(height: 8),
          Text(
            'Seleccioná la modalidad que mejor se ajuste a tu agenda.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: darkUi
                  ? Colors.white.withValues(alpha: 0.62)
                  : subtituloColor,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ],
        if (pantallaCompleta) ...[
          const SizedBox(height: 16),
          _PickerSectionLabel(
            text: 'MODALIDAD DE VIAJE',
            accent: accentGreen,
          ),
        ],
        SizedBox(height: pantallaCompleta ? 14 : 18),
        _PickerPremiumActionCard(
          icon: Icons.bolt_rounded,
          titulo: 'Ahora',
          subtitulo: 'Publicación inmediata al pool de conductores',
          accent: accentGreen,
          dark: darkUi,
          card: card,
          primary: true,
          highImpact: pantallaCompleta,
          onTap: onElegirAhora,
        ),
        const SizedBox(height: 12),
        _PickerPremiumActionCard(
          icon: Icons.event_rounded,
          titulo: 'Programado',
          subtitulo: 'Reserva con fecha y hora de recogida',
          accent: _kPickerProgramadoAccent,
          dark: darkUi,
          card: card,
          highImpact: pantallaCompleta,
          blueLume: pantallaCompleta,
          onTap: onElegirProgramado,
        ),
        if (darkUi) ...[
          const SizedBox(height: 12),
          _PickerPolicyNote(
            icon: Icons.info_outline_rounded,
            accent: _kPickerProgramadoAccent,
            text: programadoPolicy,
          ),
        ],
      ],
    );

    final Widget contenido = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!pantallaCompleta) ...[
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: muted.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],
        _PickerContentPanel(
          onDark: pantallaCompleta,
          child: opciones,
        ),
        if (pantallaCompleta) ...[
          const SizedBox(height: 20),
          _PickerSeguridadSuite(accent: accentGreen),
          const SizedBox(height: 16),
          Text(
            'A continuación definís ruta, método de pago y detalles del servicio.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.42),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              height: 1.4,
              letterSpacing: -0.1,
            ),
          ),
        ],
      ],
    );

    if (pantallaCompleta) {
      return Material(
        color: fondo,
        child: _PickerAmbientBackdrop(
          accent: accentGreen,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF121418),
                  Color(0xFF0A0A0A),
                  Color(0xFF050506),
                ],
                stops: [0.0, 0.42, 1.0],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  _PickerEnterpriseHeader(
                    accent: accentGreen,
                    onDark: true,
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.center,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                        physics: const BouncingScrollPhysics(),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: contenido,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: contenido,
        ),
      ),
    );
  }
}