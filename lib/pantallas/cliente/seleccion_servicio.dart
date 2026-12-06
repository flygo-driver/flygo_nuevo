import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:flygo_nuevo/pantallas/cliente/bola_conductores_en_ruta_cliente.dart';
import 'package:flygo_nuevo/pantallas/comun/bola_pueblo_actions.dart';
import 'package:flygo_nuevo/pantallas/cliente/programar_viaje.dart';
import 'package:flygo_nuevo/pantallas/cliente/programar_viaje_multi.dart';
import 'package:flygo_nuevo/servicios/cliente_viaje_navegacion.dart';
import 'package:flygo_nuevo/servicios/cliente_viaje_activo_gate.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/servicios/bola_pueblo_repo.dart';
import 'package:flygo_nuevo/servicios/productos_config_service.dart';
import 'package:flygo_nuevo/servicios/custom_theme_service.dart';
import 'package:flygo_nuevo/utilidades/constante.dart' show etiquetaBolaAhorroUi;
import 'package:flygo_nuevo/pantallas/servicios_extras/pools_cliente_lista.dart';
import 'package:flygo_nuevo/widgets/cliente_bloqueo_gate.dart';
import 'package:flygo_nuevo/widgets/promo_taxi_pista_animation.dart';
import 'package:flygo_nuevo/widgets/cliente_home_live_map.dart';
import 'package:flygo_nuevo/widgets/rai_direccion_inteligente_sheet.dart';
import 'package:flygo_nuevo/widgets/rai_header_logo.dart';
import 'package:flygo_nuevo/widgets/rai_tipo_viaje_picker.dart'
    show RaiTipoViajePicker;
import 'package:flygo_nuevo/design_system/rai_ds_colors.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Bloquea nuevas solicitudes Turismo desde inicio (mantenimiento temporal).
const bool kTurismoClienteEnMantenimiento = false;

/// Colores del inicio derivados del fondo real (Apariencia + claro/oscuro).
class _HomePalette {
  const _HomePalette({required this.scaffold, required this.card});

  final Color scaffold;
  final Color card;

  factory _HomePalette.of(BuildContext context) {
    final Color scaffold = Theme.of(context).scaffoldBackgroundColor;
    return _HomePalette(
      scaffold: scaffold,
      card: CustomThemeService.cardOn(scaffold),
    );
  }

  bool get scaffoldIsDark =>
      ThemeData.estimateBrightnessForColor(scaffold) == Brightness.dark;

  bool get cardIsDark =>
      ThemeData.estimateBrightnessForColor(card) == Brightness.dark;

  Color get textOnScaffold => CustomThemeService.textOn(scaffold);
  Color get textMutedScaffold => CustomThemeService.textMutedOn(scaffold);
  Color get textOnCard => CustomThemeService.textOn(card);
  Color get textMutedCard => CustomThemeService.textMutedOn(card);
  Color get borderScaffold => CustomThemeService.borderOn(scaffold);
  Color get borderCard => CustomThemeService.borderOn(card);

  /// Campo «¿A dónde vas?» y fondo del segmento no seleccionado.
  Color get inputFill => cardIsDark
      ? Colors.white.withValues(alpha: 0.07)
      : CustomThemeService.darken(card, 0.035);

  Color get cardShadow =>
      Colors.black.withValues(alpha: cardIsDark ? 0.32 : 0.08);

  /// Verde marca RAI (#00E676), no el verde tipo inDrive.
  Color get accentGreen =>
      scaffoldIsDark ? RaiDsColors.neon : const Color(0xFF16A34A);

  Color get conductoresAccent =>
      scaffoldIsDark ? RaiDsColors.gold : const Color(0xFFE8590C);

  static const Color programadoAccent = Color(0xFF38BDF8);
  static const Color ahorraAccent = Color(0xFFF59E0B);
}

const Color _kHomePureWhite = Color(0xFFFFFFFF);

const List<Shadow> _kHomeTextLiftShadow = [
  Shadow(
    color: Color(0xCC000000),
    blurRadius: 8,
    offset: Offset(0, 1.5),
  ),
];

const List<Shadow> _kHomeGreenTextShadow = [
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

List<BoxShadow> _homeElevatedShadows({
  required bool dark,
  Color? accent,
  bool primary = false,
}) {
  return [
    // sombra de contacto (botón flotando sobre el fondo)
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
    ...? (accent != null
        ? [
            BoxShadow(
              color: accent.withValues(alpha: dark ? 0.22 : 0.12),
              blurRadius: 20,
              spreadRadius: -8,
              offset: const Offset(0, 10),
            ),
          ]
        : null),
    if (primary)
      BoxShadow(
        color: const Color(0xFF00E676).withValues(alpha: dark ? 0.45 : 0.26),
        blurRadius: 32,
        spreadRadius: -10,
        offset: const Offset(0, 14),
      ),
    // halo superior (luz que “levanta” el borde hacia arriba)
    BoxShadow(
      color: Colors.white.withValues(alpha: dark ? 0.12 : 0.18),
      blurRadius: 6,
      spreadRadius: -4,
      offset: const Offset(0, -3),
    ),
  ];
}

/// Bisél luminoso (borde alto arriba/izq, sombra abajo/der).
class _HomeRaisedBevelOverlay extends StatelessWidget {
  const _HomeRaisedBevelOverlay({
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
          // cúpula de luz arriba (efecto 3D / relieve)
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
          // sombra interior abajo (profundidad)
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
          // Sin borderRadius + lados de color distinto (assert de Flutter en paint).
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

/// Tarjeta **Ahora** (verde sólido, como referencia visual del inicio).
BoxDecoration _homeAhoraFilledDecoration({required bool dark}) {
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
    boxShadow: _homeElevatedShadows(
      dark: dark,
      primary: true,
      accent: const Color(0xFF00E676),
    ),
  );
}

/// Tarjetas secundarias (Programado, Ahorra, Conductores).
BoxDecoration _homeSecondaryCardDecoration({
  required _HomePalette palette,
  required Color accent,
}) {
  final bool dark = palette.scaffoldIsDark;
  const Color surface = Color(0xFF050608);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(18),
    color: dark ? surface : palette.card,
    gradient: dark
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(surface, Colors.white, 0.05)!,
              surface,
              const Color(0xFF020203),
            ],
            stops: const [0.0, 0.45, 1.0],
          )
        : null,
    boxShadow: _homeElevatedShadows(dark: dark, accent: accent),
  );
}

BoxDecoration _homePremiumCardDecoration({
  required _HomePalette palette,
  required Color accent,
  bool primary = false,
}) {
  if (primary) {
    return _homeAhoraFilledDecoration(dark: palette.scaffoldIsDark);
  }
  return _homeSecondaryCardDecoration(palette: palette, accent: accent);
}

String? _primerNombreUsuario() {
  final String? nombre = FirebaseAuth.instance.currentUser?.displayName?.trim();
  if (nombre == null || nombre.isEmpty) return null;
  final String primero = nombre.split(RegExp(r'\s+')).first;
  if (primero.isEmpty) return null;
  return primero[0].toUpperCase() + primero.substring(1).toLowerCase();
}

class SeleccionServicio extends StatelessWidget {
  const SeleccionServicio({super.key, this.bannerEncabezado});

  /// Aviso opcional (p. ej. completar registro tras Google) — no bloquea el uso de la app.
  final Widget? bannerEncabezado;

  @override
  Widget build(BuildContext context) {
    // Gate de SOLO LECTURA: si `usuarios/{uid}.bloqueado == true`, muestra
    // pantalla de "Cuenta bloqueada" en vez de permitir acceder a los flujos
    // de pedir/programar viaje. No modifica navegación ni escribe en
    // Firestore; el desbloqueo se hace desde el panel admin existente.
    return ClienteBloqueoGate(
      child: _buildContenido(context),
    );
  }

  Widget _buildContenido(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ProductosConfigService.revision,
      builder: (context, _, __) => _buildHome(context),
    );
  }

  Widget _buildHome(BuildContext context) {
    // El fondo viene del Theme global (que el usuario puede personalizar
    // desde Apariencia). Los textos se calculan automáticamente por contraste
    // WCAG sobre ese fondo, así sea blanco, negro, rojo, amarillo, etc.
    final _HomePalette palette = _HomePalette.of(context);
    final Color bgScaffold = palette.scaffold;
    final Color appBarBg = bgScaffold;
    final Color textPrimary = palette.textOnScaffold;
    final Color textMuted = palette.textMutedScaffold;
    final Color promoBorder = palette.borderScaffold;
    final Color promoBg = palette.card;
    final Color verConductoresColor = palette.conductoresAccent;
    final String? primerNombre = _primerNombreUsuario();

    return Scaffold(
      backgroundColor: bgScaffold,
      appBar: AppBar(
        backgroundColor: appBarBg,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        centerTitle: true,
        toolbarHeight: 56,
        elevation: 0,
        title: const RaiHeaderLogo(height: 38),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 72),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                slivers: [
                  if (bannerEncabezado != null)
                    SliverToBoxAdapter(child: bannerEncabezado!),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        bannerEncabezado != null ? 8 : 20,
                        20,
                        10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (primerNombre != null && palette.scaffoldIsDark)
                            Text.rich(
                              TextSpan(
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.7,
                                  height: 1.12,
                                ),
                                children: [
                                  const TextSpan(text: '¡Hola, '),
                                  TextSpan(
                                    text: '$primerNombre!',
                                    style: TextStyle(color: palette.accentGreen),
                                  ),
                                ],
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            )
                          else
                            Text(
                              primerNombre != null
                                  ? '¡Hola, $primerNombre!'
                                  : '¿A dónde vamos hoy?',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.7,
                                height: 1.12,
                              ),
                            ),
                          const SizedBox(height: 8),
                          Text(
                            primerNombre != null
                                ? 'Ingresa tu destino y pide tu viaje en minutos'
                                : 'Toca abajo para pedir tu viaje en minutos',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: textMuted,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                      child: _HomeSearchDestinoBar(
                        onElegirTipo: (programar) {
                          unawaited(ClienteViajeNavegacion.pushTrasVerificacion(
                            context,
                            ProgramarViaje(modoAhora: !programar),
                          ));
                        },
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: _HomeTipoViajeCards(
                        onPedirAhora: () {
                          unawaited(ClienteViajeNavegacion.pushTrasVerificacion(
                            context,
                            const ProgramarViaje(modoAhora: true),
                          ));
                        },
                        onProgramar: () {
                          unawaited(ClienteViajeNavegacion.pushTrasVerificacion(
                            context,
                            const ProgramarViaje(modoAhora: false),
                          ));
                        },
                      ),
                    ),
                  ),
                  if (ProductosConfigService.muestraBola ||
                      ProductosConfigService.muestraConductoresEnRuta)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (ProductosConfigService.muestraBola) ...[
                              StreamBuilder<Map<String, String>?>(
                                stream: BolaPuebloRepo.streamBolaActivaCliente(
                                  FirebaseAuth.instance.currentUser?.uid ?? '',
                                ),
                                builder: (context, bolaSnap) {
                                  final Map<String, String>? bolaActiva =
                                      bolaSnap.data;
                                  return _FeaturedBolaAhorroCard(
                                    bolaActiva: bolaActiva,
                                    onTap: () {
                                      unawaited(
                                        BolaPuebloDialogs.entrarBolaDesdeCliente(
                                          context: context,
                                          bolaActiva: bolaActiva,
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (ProductosConfigService.muestraConductoresEnRuta)
                              _HomeConductoresTile(
                                onTap: () async {
                                  if (!await ClienteViajeActivoGate
                                      .intentarFlujoNuevoViaje(context)) {
                                    return;
                                  }
                                  if (!context.mounted) return;
                                  NavigationService.pushEnTabShell(
                                    context,
                                    const BolaConductoresEnRutaClientePage(),
                                  );
                                },
                                accentColor: verConductoresColor,
                              ),
                          ],
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                      child: Text(
                        'Servicios',
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: _HomeExtrasServiceGrid(
                        onViajeAhora: () {
                          unawaited(ClienteViajeNavegacion.pushTrasVerificacion(
                            context,
                            const ProgramarViaje(modoAhora: true),
                          ));
                        },
                        onProgramado: () {
                          unawaited(ClienteViajeNavegacion.pushTrasVerificacion(
                            context,
                            const ProgramarViaje(modoAhora: false),
                          ));
                        },
                        onMultiparada: () {
                          unawaited(ClienteViajeNavegacion.pushTrasVerificacion(
                            context,
                            const ProgramarViajeMulti(),
                          ));
                        },
                        onMotor: () {
                          unawaited(ClienteViajeNavegacion.pushTrasVerificacion(
                            context,
                            const ProgramarViaje(
                              modoAhora: true,
                              tipoServicio: 'motor',
                            ),
                          ));
                        },
                        onGiras: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const PoolsClienteLista(tipo: 'todos'),
                            ),
                          );
                        },
                        onTurismo: () => _mostrarEleccionTurismo(context),
                        onCorporativo: () {
                          unawaited(
                            ClienteViajeNavegacion.pushCorporativoHub(context),
                          );
                        },
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: promoBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: promoBorder),
                            ),
                            child: const ClipRRect(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(15)),
                              child: PromoTaxiPistaAnimation(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ClienteHomeLiveMap(
                            accentGreen: palette.accentGreen,
                            isDark: palette.scaffoldIsDark,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              minimum: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Center(
                  child: Text(
                    'by Rai Driver',
                    style: TextStyle(
                      fontSize: 11,
                      color: textMuted,
                      letterSpacing: 1.35,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Turismo: elegir Ahora o Programar con el mismo diseño de tarjetas.
  Future<void> _mostrarEleccionTurismo(BuildContext context) async {
    if (!context.mounted) return;
    if (kTurismoClienteEnMantenimiento) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Turismo RAI'),
          content: const Text(
            'Estamos dando mantenimiento a esta sección.\n\n'
            'Pronto estará disponible de nuevo. Gracias por tu paciencia.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
      return;
    }
    // Mismo arranque que Motor / «Ahora»: catálogo turístico dentro de [ProgramarViaje].
    _abrirTurismoDesdeInicio(context, modoAhora: true);
  }

  void _abrirTurismoDesdeInicio(
    BuildContext context, {
    required bool modoAhora,
  }) {
    if (!context.mounted) return;
    unawaited(ClienteViajeNavegacion.pushTrasVerificacion(
      context,
      ProgramarViaje(
        modoAhora: modoAhora,
        tipoServicio: 'turismo',
      ),
    ));
  }
}

/// Spec interno para cada cuadrito de servicio.
class _ServiceTileSpec {
  const _ServiceTileSpec({
    required this.icon,
    required this.title,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final Color accent;
  final VoidCallback onTap;
}

/// Grilla compacta de servicios (mismo flujo que antes, diseño moderno).
class _HomeExtrasServiceGrid extends StatelessWidget {
  const _HomeExtrasServiceGrid({
    required this.onViajeAhora,
    required this.onProgramado,
    required this.onMultiparada,
    required this.onMotor,
    required this.onGiras,
    required this.onTurismo,
    required this.onCorporativo,
  });

  final VoidCallback onViajeAhora;
  final VoidCallback onProgramado;
  final VoidCallback onMultiparada;
  final VoidCallback onMotor;
  final VoidCallback onGiras;
  final VoidCallback onTurismo;
  final VoidCallback onCorporativo;

  @override
  Widget build(BuildContext context) {
    final _HomePalette p = _HomePalette.of(context);
    const int cols = 3;

    final tiles = <_ServiceTileSpec>[
      _ServiceTileSpec(
        icon: PhosphorIconsFill.lightning,
        title: 'Pide ahora',
        accent: p.accentGreen,
        onTap: onViajeAhora,
      ),
      _ServiceTileSpec(
        icon: PhosphorIconsFill.calendarBlank,
        title: 'Programado',
        accent: _HomePalette.programadoAccent,
        onTap: onProgramado,
      ),
      if (ProductosConfigService.muestraMultiparada)
        _ServiceTileSpec(
          icon: PhosphorIconsFill.signpost,
          title: 'Paradas múltiples',
          accent: const Color(0xFFFF5C8A),
          onTap: onMultiparada,
        ),
      if (ProductosConfigService.muestraMotor)
        _ServiceTileSpec(
          icon: PhosphorIconsFill.motorcycle,
          title: 'Motores',
          accent: RaiDsColors.gold,
          onTap: onMotor,
        ),
      if (ProductosConfigService.muestraGiras)
        _ServiceTileSpec(
          icon: PhosphorIconsFill.bus,
          title: 'Giras y excursiones',
          accent: RaiDsColors.blue,
          onTap: onGiras,
        ),
      if (ProductosConfigService.muestraTurismo)
        _ServiceTileSpec(
          icon: PhosphorIconsFill.airplaneTilt,
          title: 'Turismo',
          accent: RaiDsColors.purple,
          onTap: onTurismo,
        ),
      if (ProductosConfigService.muestraCorporativo)
        _ServiceTileSpec(
          icon: PhosphorIconsFill.buildings,
          title: 'Corporativo',
          accent: RaiDsColors.blue,
          onTap: onCorporativo,
        ),
    ];

    if (tiles.isEmpty) return const SizedBox.shrink();

    final Widget grid = LayoutBuilder(
          builder: (context, constraints) {
            const double gap = 8;
            final double cellW =
                (constraints.maxWidth - gap * (cols - 1)) / cols;
            final double box = cellW * 0.96;

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
                childAspectRatio: 1.0,
              ),
              itemCount: tiles.length,
              itemBuilder: (context, index) {
                final _ServiceTileSpec spec = tiles[index];
                return _HomeServiceGridTile(
                  icon: spec.icon,
                  title: spec.title,
                  accent: spec.accent,
                  boxSize: box,
                  onTap: spec.onTap,
                );
              },
            );
          },
        );

    if (p.scaffoldIsDark) {
      return grid;
    }

    return DecoratedBox(
      decoration: _homeSecondaryCardDecoration(
        palette: p,
        accent: p.accentGreen,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
        child: grid,
      ),
    );
  }
}

class _HomeServiceGridTile extends StatelessWidget {
  const _HomeServiceGridTile({
    required this.icon,
    required this.title,
    required this.accent,
    required this.onTap,
    required this.boxSize,
  });

  final IconData icon;
  final String title;
  final Color accent;
  final VoidCallback onTap;
  final double boxSize;

  @override
  Widget build(BuildContext context) {
    final _HomePalette p = _HomePalette.of(context);
    final double radius = boxSize * 0.18;
    final double iconSize = (boxSize * 0.30).clamp(22.0, 32.0);
    final bool largo = title.length > 12;
    final Color surface =
        p.scaffoldIsDark ? const Color(0xFF050608) : p.card;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        splashColor: accent.withValues(alpha: 0.12),
        child: Center(
          child: Container(
            width: boxSize,
            height: boxSize,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(radius),
              boxShadow: _homeElevatedShadows(
                dark: p.scaffoldIsDark,
                accent: accent,
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: _HomeRaisedBevelOverlay(
                    borderRadius: radius,
                    accent: accent,
                    prominent: true,
                  ),
                ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: largo ? 5 : 7,
                vertical: 8,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: accent.withValues(
                        alpha: p.scaffoldIsDark ? 0.16 : 0.12,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.20),
                          blurRadius: 10,
                          spreadRadius: -2,
                        ),
                      ],
                    ),
                    child: Icon(icon, color: accent, size: iconSize * 0.92),
                  ),
                  SizedBox(height: largo ? 4 : 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        maxLines: largo ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.scaffoldIsDark
                              ? _kHomePureWhite
                              : p.textOnCard,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                          letterSpacing: -0.15,
                        ),
                      ),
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
    );
  }
}

/// Barra de búsqueda de destino (abre selector Ahora/Programado).
class _HomeSearchDestinoBar extends StatelessWidget {
  const _HomeSearchDestinoBar({required this.onElegirTipo});

  final void Function(bool programar) onElegirTipo;

  Future<void> _abrirBusqueda(BuildContext context) async {
    final bool? programar = await RaiTipoViajePicker.mostrar(context);
    if (programar == null || !context.mounted) return;
    onElegirTipo(programar);
  }

  Future<void> _abrirDestinoConVoz(BuildContext context) async {
    final det = await RaiDireccionInteligenteSheet.mostrar(context);
    if (det == null || !context.mounted) return;
    final bool? programar = await RaiTipoViajePicker.mostrar(context);
    if (programar == null || !context.mounted) return;
    unawaited(ClienteViajeNavegacion.pushTrasVerificacion(
      context,
      ProgramarViaje(
        modoAhora: !programar,
        destinoPrecargado: det.displayLabel,
        latDestinoPrecargado: det.lat,
        lonDestinoPrecargado: det.lon,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final _HomePalette palette = _HomePalette.of(context);
    final bool dark = palette.scaffoldIsDark;
    final Color destinoFill = dark
        ? const Color(0xFF060708)
        : const Color(0xFFF7F8FA);
    final Color destinoMuted =
        dark ? _kHomePureWhite : const Color(0xFF4B5563);
    final Color destinoIcon =
        dark ? RaiDsColors.neon : const Color(0xFF15803D);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _abrirBusqueda(context),
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          decoration: BoxDecoration(
            color: destinoFill,
            borderRadius: BorderRadius.circular(18),
            boxShadow: _homeElevatedShadows(
              dark: dark,
              accent: dark ? RaiDsColors.neon : null,
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: _HomeRaisedBevelOverlay(
                  borderRadius: 18,
                  accent: dark ? RaiDsColors.neon : null,
                  prominent: true,
                ),
              ),
              Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            child: Row(
              children: [
                Icon(Icons.location_on_rounded, color: destinoIcon, size: 23),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Ingresa tu destino',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: destinoMuted,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      shadows: dark ? _kHomeTextLiftShadow : null,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dictar destino con RAI',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  icon: Icon(
                    Icons.mic_none_rounded,
                    color: destinoIcon,
                    size: 22,
                  ),
                  onPressed: () => _abrirDestinoConVoz(context),
                ),
              ],
            ),
          ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjetas Ahora / Programado en el inicio (mismo diseño del mockup).
class _HomeTipoViajeCards extends StatelessWidget {
  const _HomeTipoViajeCards({
    required this.onPedirAhora,
    required this.onProgramar,
  });

  final VoidCallback onPedirAhora;
  final VoidCallback onProgramar;

  @override
  Widget build(BuildContext context) {
    final _HomePalette p = _HomePalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '¿Qué tipo de viaje quieres?',
          style: TextStyle(
            color: p.textOnScaffold,
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 12),
        _HomePremiumActionCard(
          icon: Icons.bolt_rounded,
          titulo: 'Ahora',
          subtitulo: 'Pide un viaje al instante',
          accent: p.accentGreen,
          palette: p,
          primary: true,
          onTap: onPedirAhora,
        ),
        const SizedBox(height: 10),
        _HomePremiumActionCard(
          icon: Icons.event_rounded,
          titulo: 'Programado',
          subtitulo: 'Elige día y hora',
          accent: _HomePalette.programadoAccent,
          palette: p,
          onTap: onProgramar,
        ),
      ],
    );
  }
}

class _HomePremiumActionCard extends StatefulWidget {
  const _HomePremiumActionCard({
    required this.icon,
    required this.titulo,
    required this.subtitulo,
    required this.accent,
    required this.palette,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String titulo;
  final String subtitulo;
  final Color accent;
  final _HomePalette palette;
  final VoidCallback onTap;
  final bool primary;

  @override
  State<_HomePremiumActionCard> createState() => _HomePremiumActionCardState();
}

class _HomePremiumActionCardState extends State<_HomePremiumActionCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final _HomePalette p = widget.palette;
    final Color accent = widget.accent;
    final bool primary = widget.primary;
    final double radius = primary ? 20.0 : 18.0;
    final BoxDecoration deco = _homePremiumCardDecoration(
      palette: p,
      accent: accent,
      primary: primary,
    );
    final bool filledGreen = primary;
    final bool dark = p.scaffoldIsDark;
    final Color titleColor = filledGreen
        ? _kHomePureWhite
        : (dark ? _kHomePureWhite : p.textOnCard);
    final Color subtitleColor = filledGreen
        ? _kHomePureWhite
        : (dark ? _kHomePureWhite : p.textMutedCard);
    final Color trailColor = filledGreen
        ? _kHomePureWhite
        : (dark ? _kHomePureWhite : p.textMutedCard);
    final List<Shadow>? titleShadows = filledGreen
        ? _kHomeGreenTextShadow
        : (dark ? _kHomeTextLiftShadow : null);
    final List<Shadow>? subtitleShadows = filledGreen
        ? _kHomeGreenTextShadow
        : (dark ? _kHomeTextLiftShadow : null);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, _pressed ? 2.5 : -3.5, 0),
      child: AnimatedScale(
      scale: _pressed ? 0.988 : 1.0,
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
          splashColor: accent.withValues(alpha: 0.12),
          highlightColor: accent.withValues(alpha: 0.06),
          child: Ink(
            decoration: deco,
            child: Stack(
              children: [
                Positioned.fill(
                  child: _HomeRaisedBevelOverlay(
                    borderRadius: radius,
                    accent: filledGreen
                        ? const Color(0xFFC8FFD8)
                        : accent,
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
                    vertical: primary ? 15 : 13,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: primary ? 52 : 48,
                        height: primary ? 52 : 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: filledGreen
                              ? const Color(0xFF0A5C32)
                              : accent.withValues(
                                  alpha: p.scaffoldIsDark ? 0.18 : 0.10,
                                ),
                          border: Border.all(
                            color: filledGreen
                                ? _kHomePureWhite.withValues(alpha: 0.55)
                                : accent.withValues(alpha: 0.40),
                            width: filledGreen ? 1.6 : 1.0,
                          ),
                          boxShadow: filledGreen
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.28),
                                    blurRadius: 12,
                                    spreadRadius: -2,
                                  ),
                                ],
                        ),
                        child: Icon(
                          widget.icon,
                          color: filledGreen ? _kHomePureWhite : accent,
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
                                fontSize: primary ? 17.5 : 16.5,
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
                                ? _kHomePureWhite.withValues(alpha: 0.50)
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
  }
}

/// Tile compacto: conductores en ruta cerca del usuario.
class _HomeConductoresTile extends StatelessWidget {
  const _HomeConductoresTile({
    required this.onTap,
    required this.accentColor,
  });

  final VoidCallback onTap;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final _HomePalette p = _HomePalette.of(context);
    return _HomePremiumActionCard(
      icon: Icons.directions_car_filled_rounded,
      titulo: 'Conductores en ruta',
      subtitulo: 'Ver quién pasa cerca de ti',
      accent: accentColor,
      palette: p,
      onTap: onTap,
    );
  }
}

/// Bola Ahorro: misma tarjeta premium que el resto del inicio.
class _FeaturedBolaAhorroCard extends StatelessWidget {
  const _FeaturedBolaAhorroCard({
    required this.onTap,
    this.bolaActiva,
  });

  final VoidCallback onTap;
  final Map<String, String>? bolaActiva;

  String get _subtitle {
    if (bolaActiva == null) {
      return 'Viajes compartidos · hasta 50% menos';
    }
    switch ((bolaActiva!['estado'] ?? '').toString()) {
      case 'abierta':
        return 'Pedido activo — continuar';
      case 'acordada':
        return 'Precio acordado — continuar';
      case 'en_curso':
        return 'En viaje — abrir';
      default:
        return 'Ahorra activo — continuar';
    }
  }

  @override
  Widget build(BuildContext context) {
    final _HomePalette p = _HomePalette.of(context);
    return _HomePremiumActionCard(
      icon: Icons.savings_rounded,
      titulo: etiquetaBolaAhorroUi,
      subtitulo: _subtitle,
      accent: _HomePalette.ahorraAccent,
      palette: p,
      onTap: onTap,
    );
  }
}
