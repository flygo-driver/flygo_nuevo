import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flygo_nuevo/servicios/calculadora_costos_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_service_unificado.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';

typedef CotizarOpcionVehiculoResumen = Future<double> Function({
  required bool esMotor,
  String? tipoVehiculo,
});

typedef ProgramarViajeConfirmarVehiculoTap = void Function({
  required String tipo,
  double? precioRd,
});

class _PreciosVehiculosCarga {
  const _PreciosVehiculosCarga({
    required this.porTipo,
    this.precioMotor,
  });

  final Map<String, int> porTipo;
  final double? precioMotor;
}

class _PaletaVehiculo {
  const _PaletaVehiculo({
    required this.gradiente,
    required this.glow,
    required this.subtitulo,
  });

  final List<Color> gradiente;
  final Color glow;
  final String subtitulo;
}

/// Lista vertical de tipos de vehículo con precio (solo presentación).
class ProgramarViajeListaVehiculosPrecio extends StatefulWidget {
  const ProgramarViajeListaVehiculosPrecio({
    super.key,
    required this.tipoSeleccionado,
    required this.onSeleccionar,
    required this.distanciaKm,
    required this.precioCalculado,
    required this.idaYVuelta,
    required this.peaje,
    required this.textPrimary,
    required this.textMuted,
    required this.accent,
    this.metodoPagoCategoria = 'efectivo',
    this.mapFloating = false,
    this.strongChrome = false,
    this.motorActivo = false,
    this.incluirMotor = false,
    this.onSeleccionarMotor,
    this.onSeleccionarVehiculoNormal,
    this.onConfirmarVehiculo,
    this.onConfirmarMotor,
    this.cotizarOpcion,
    this.tiposVehiculoOverride,
  });

  final String tipoSeleccionado;
  final ValueChanged<String> onSeleccionar;
  final double distanciaKm;
  final double precioCalculado;
  final bool idaYVuelta;
  final double peaje;
  final Color textPrimary;
  final Color textMuted;
  final Color accent;
  /// efectivo | transferencia | tarjeta — solo afecta el monto mostrado.
  final String metodoPagoCategoria;
  final bool mapFloating;
  final bool strongChrome;
  final bool motorActivo;
  final bool incluirMotor;
  final VoidCallback? onSeleccionarMotor;
  final VoidCallback? onSeleccionarVehiculoNormal;
  final ProgramarViajeConfirmarVehiculoTap? onConfirmarVehiculo;
  final VoidCallback? onConfirmarMotor;
  final CotizarOpcionVehiculoResumen? cotizarOpcion;
  /// Turismo u otros flujos: misma UI, distinto conjunto (p. ej. 5 clases pool).
  final List<String>? tiposVehiculoOverride;

  @override
  State<ProgramarViajeListaVehiculosPrecio> createState() =>
      _ProgramarViajeListaVehiculosPrecioState();
}

class _ProgramarViajeListaVehiculosPrecioState
    extends State<ProgramarViajeListaVehiculosPrecio> {
  static const List<String> _tiposDefault =
      TarifaServiceUnificado.tiposVehiculoNormal;

  List<String> get _tipos =>
      widget.tiposVehiculoOverride ?? _tiposDefault;

  static const String _claveMotor = '__motor__';

  /// Resalte de fila elegida (todas las clases de vehículo).
  static const Color _colorSeleccion = Color(0xFFFF9800);

  Future<_PreciosVehiculosCarga>? _preciosFuture;
  Object? _preciosKey;

  @override
  void didUpdateWidget(covariant ProgramarViajeListaVehiculosPrecio oldWidget) {
    super.didUpdateWidget(oldWidget);
    final Object key = _cacheKey();
    if (_preciosKey != key) {
      _preciosKey = key;
      _preciosFuture = _cargarPrecios();
    }
  }

  @override
  void initState() {
    super.initState();
    _preciosKey = _cacheKey();
    _preciosFuture = _cargarPrecios();
  }

  /// No incluir [tipoSeleccionado] ni [motorActivo]: cambiar fila no debe
  /// relanzar N cotizaciones secuenciales (quedaba todo en spinner).
  Object _cacheKey() => (
        widget.distanciaKm,
        widget.precioCalculado,
        widget.idaYVuelta,
        widget.peaje,
        widget.metodoPagoCategoria,
        widget.incluirMotor,
        widget.tiposVehiculoOverride,
      );

  double _totalMostradoAlCliente(double tarifaBase) =>
      CalculadoraCostosService.totalPasajero(
        tarifaBase,
        widget.metodoPagoCategoria,
      );

  String _rdMostrado(double tarifaBase) =>
      FormatosMoneda.rd(_totalMostradoAlCliente(tarifaBase));

  static _PaletaVehiculo _paleta(String tipo) {
    switch (tipo) {
      case _claveMotor:
        return const _PaletaVehiculo(
          gradiente: <Color>[Color(0xFF00E5FF), Color(0xFFFF6B35)],
          glow: Color(0xFF00E5FF),
          subtitulo: 'Más económico',
        );
      case 'Jeepeta':
        return const _PaletaVehiculo(
          gradiente: <Color>[Color(0xFF4F8CFF), Color(0xFF7C3AED)],
          glow: Color(0xFF6366F1),
          subtitulo: 'SUV cómoda',
        );
      case 'Minivan':
        return const _PaletaVehiculo(
          gradiente: <Color>[Color(0xFFA855F7), Color(0xFFEC4899)],
          glow: Color(0xFFD946EF),
          subtitulo: 'Grupo pequeño',
        );
      case 'Minibús':
        return const _PaletaVehiculo(
          gradiente: <Color>[Color(0xFFFBBF24), Color(0xFFF97316)],
          glow: Color(0xFFF59E0B),
          subtitulo: 'Hasta 12 pax',
        );
      case 'AutobusGuagua':
        return const _PaletaVehiculo(
          gradiente: <Color>[Color(0xFFFF4D6D), Color(0xFFFF8FA3)],
          glow: Color(0xFFF43F5E),
          subtitulo: 'Grupo grande',
        );
      default:
        return const _PaletaVehiculo(
          gradiente: <Color>[Color(0xFF00FFA3), Color(0xFF00C9FF)],
          glow: Color(0xFF10B981),
          subtitulo: 'Estándar urbano',
        );
    }
  }

  String _etiqueta(String tipo) {
    switch (tipo) {
      case 'AutobusGuagua':
        return 'Bus / Guagua';
      case 'Minibús':
        return 'Minibús';
      case _claveMotor:
        return 'Motor';
      default:
        return tipo;
    }
  }

  IconData _icono(String tipo) {
    switch (tipo) {
      case 'Jeepeta':
        return Icons.airport_shuttle_rounded;
      case 'Minivan':
        return Icons.directions_bus_rounded;
      case 'Minibús':
        return Icons.airport_shuttle_outlined;
      case 'AutobusGuagua':
        return Icons.directions_bus_filled_rounded;
      case _claveMotor:
        return Icons.two_wheeler_rounded;
      default:
        return Icons.directions_car_filled_rounded;
    }
  }

  Future<_PreciosVehiculosCarga> _cargarPrecios() async {
    final Map<String, int> porTipo = <String, int>{};
    double? precioMotor;

    if (widget.distanciaKm > 0 && widget.cotizarOpcion != null) {
      if (widget.incluirMotor) {
        if (widget.motorActivo && widget.precioCalculado > 0) {
          precioMotor = widget.precioCalculado;
        } else {
          final double p = await widget.cotizarOpcion!(
            esMotor: true,
            tipoVehiculo: null,
          );
          if (p > 0) precioMotor = p;
        }
      }

      await Future.wait<void>(_tipos.map((String tipo) async {
        if (!widget.motorActivo &&
            tipo == widget.tipoSeleccionado &&
            widget.precioCalculado > 0) {
          porTipo[tipo] = (widget.precioCalculado * 100).round();
          return;
        }
        final double p = await widget.cotizarOpcion!(
          esMotor: false,
          tipoVehiculo: tipo,
        );
        if (p > 0) {
          porTipo[tipo] = (p * 100).round();
        }
      }));
      return _PreciosVehiculosCarga(porTipo: porTipo, precioMotor: precioMotor);
    }

    final TarifaServiceUnificado servicio = TarifaServiceUnificado();
    await servicio.recargarConfiguracionTarifas();
    if (widget.distanciaKm > 0) {
      await Future.wait<void>(_tipos.map((String tipo) async {
        final res = await servicio.calcularPrecioConDesglose(
          tipoServicio: 'normal',
          tipoVehiculo: tipo,
          distanciaKm: widget.distanciaKm,
          idaVuelta: widget.idaYVuelta,
          peaje: widget.peaje,
        );
        if (res.precio.isFinite && res.precio > 0) {
          porTipo[tipo] = (res.precio * 100).round();
        }
      }));
      if (widget.incluirMotor) {
        final res = await servicio.calcularPrecioConDesglose(
          tipoServicio: 'motor',
          distanciaKm: widget.distanciaKm,
          idaVuelta: widget.idaYVuelta,
          peaje: widget.peaje,
        );
        if (res.precio.isFinite && res.precio > 0) {
          precioMotor = res.precio;
        }
      }
    }
    return _PreciosVehiculosCarga(porTipo: porTipo, precioMotor: precioMotor);
  }

  @override
  Widget build(BuildContext context) {
    final bool mostrarPrecios =
        widget.distanciaKm > 0 && widget.precioCalculado > 0;

    if (!mostrarPrecios) {
      return _listaSinPrecios();
    }

    return FutureBuilder<_PreciosVehiculosCarga>(
      future: _preciosFuture,
      builder: (context, snap) {
        final Map<String, int> precios = snap.data?.porTipo ?? <String, int>{};
        final double? precioMotor = snap.data?.precioMotor;
        final bool cargando = snap.connectionState == ConnectionState.waiting;

        final List<Widget> filas = <Widget>[];

        if (widget.incluirMotor) {
          final bool sel = widget.motorActivo;
          final String? precioTexto = sel
              ? _rdMostrado(widget.precioCalculado)
              : (precioMotor != null ? _rdMostrado(precioMotor!) : null);
          filas.add(
            _filaVehiculo(
              tipo: _claveMotor,
              etiqueta: _etiqueta(_claveMotor),
              icono: _icono(_claveMotor),
              paleta: _paleta(_claveMotor),
              seleccionado: sel,
              precioTexto: precioTexto,
              cargandoPrecio: cargando && precioTexto == null,
              onTap: () {
                if (widget.motorActivo) {
                  widget.onConfirmarMotor?.call();
                  return;
                }
                widget.onSeleccionarMotor?.call();
              },
            ),
          );
        }

        for (final String tipo in _tipos) {
          final bool sel = !widget.motorActivo && tipo == widget.tipoSeleccionado;
          final int? cents = precios[tipo];
          final String? precioTexto = cents != null && cents > 0
              ? _rdMostrado(cents / 100.0)
              : (sel ? _rdMostrado(widget.precioCalculado) : null);
          filas.add(
            _filaVehiculo(
              tipo: tipo,
              etiqueta: _etiqueta(tipo),
              icono: _icono(tipo),
              paleta: _paleta(tipo),
              seleccionado: sel,
              precioTexto: precioTexto,
              cargandoPrecio: cargando && precioTexto == null,
              onTap: () {
                if (widget.motorActivo) {
                  widget.onSeleccionarVehiculoNormal?.call();
                  return;
                }
                final double? precioRd = cents != null && cents > 0
                    ? cents / 100.0
                    : (sel && widget.precioCalculado > 0
                        ? widget.precioCalculado
                        : null);
                if (widget.onConfirmarVehiculo != null) {
                  widget.onConfirmarVehiculo!(
                    tipo: tipo,
                    precioRd: precioRd,
                  );
                  return;
                }
                widget.onSeleccionar(tipo);
              },
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: filas,
        );
      },
    );
  }

  Widget _listaSinPrecios() {
    final List<Widget> filas = <Widget>[];
    if (widget.incluirMotor) {
      filas.add(
        _filaVehiculo(
          tipo: _claveMotor,
          etiqueta: _etiqueta(_claveMotor),
          icono: _icono(_claveMotor),
          paleta: _paleta(_claveMotor),
          seleccionado: widget.motorActivo,
          precioTexto: widget.motorActivo && widget.precioCalculado > 0
              ? _rdMostrado(widget.precioCalculado)
              : null,
          onTap: () => widget.onSeleccionarMotor?.call(),
        ),
      );
    }
    for (final String tipo in _tipos) {
      final bool sel = !widget.motorActivo && tipo == widget.tipoSeleccionado;
      filas.add(
        _filaVehiculo(
          tipo: tipo,
          etiqueta: _etiqueta(tipo),
          icono: _icono(tipo),
          paleta: _paleta(tipo),
          seleccionado: sel,
          precioTexto: sel && widget.precioCalculado > 0
              ? _rdMostrado(widget.precioCalculado)
              : null,
          onTap: () {
            if (widget.motorActivo) {
              widget.onSeleccionarVehiculoNormal?.call();
              return;
            }
            final double? precioRd = sel && widget.precioCalculado > 0
                ? widget.precioCalculado
                : null;
            if (widget.onConfirmarVehiculo != null) {
              widget.onConfirmarVehiculo!(
                tipo: tipo,
                precioRd: precioRd,
              );
              return;
            }
            widget.onSeleccionar(tipo);
          },
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: filas,
    );
  }

  Widget _filaVehiculo({
    required String tipo,
    required String etiqueta,
    required IconData icono,
    required _PaletaVehiculo paleta,
    required bool seleccionado,
    required VoidCallback onTap,
    String? precioTexto,
    bool cargandoPrecio = false,
  }) {
    final Color bordeInactivo = widget.mapFloating
        ? Colors.white.withValues(alpha: 0.14)
        : widget.textMuted.withValues(alpha: 0.22);
    final Color precioColor =
        seleccionado ? _colorSeleccion : widget.textPrimary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: seleccionado
                  ? <BoxShadow>[
                      BoxShadow(
                        color: _colorSeleccion.withValues(alpha: 0.42),
                        blurRadius: 20,
                        spreadRadius: 0,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: seleccionado
                          ? <Color>[
                              _colorSeleccion.withValues(alpha: 0.22),
                              _colorSeleccion.withValues(alpha: 0.08),
                            ]
                          : <Color>[
                              const Color(0xFF141B2D).withValues(alpha: 0.92),
                              const Color(0xFF0D1220).withValues(alpha: 0.88),
                            ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(
                      color: seleccionado ? _colorSeleccion : bordeInactivo,
                      width: seleccionado ? 2 : 1,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (cargandoPrecio)
                          SizedBox(
                            height: 38,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: paleta.glow,
                                ),
                              ),
                            ),
                          )
                        else if (precioTexto != null)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              precioTexto,
                              maxLines: 1,
                              style: TextStyle(
                                color: precioColor,
                                fontSize: seleccionado ? 34 : 30,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1.2,
                                height: 1.05,
                              ),
                            ),
                          )
                        else
                          Icon(
                            Icons.chevron_right_rounded,
                            color: widget.textMuted,
                            size: 28,
                          ),
                        const SizedBox(height: 10),
                        Container(
                          height: 1,
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: <Color>[
                                (seleccionado ? _colorSeleccion : paleta.glow)
                                    .withValues(
                                  alpha: seleccionado ? 0.55 : 0.28,
                                ),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: paleta.gradiente,
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: paleta.glow.withValues(alpha: 0.40),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Icon(icono, color: Colors.white, size: 22),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    etiqueta,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: widget.textPrimary,
                                      fontSize: 15,
                                      fontWeight: seleccionado
                                          ? FontWeight.w900
                                          : FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    paleta.subtitulo,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: widget.textMuted,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (seleccionado)
                              Icon(
                                Icons.check_circle_rounded,
                                color: _colorSeleccion,
                                size: 22,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
