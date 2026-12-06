import 'package:flutter/material.dart';

/// Política única del bottom sheet en **viaje en curso (cliente)**.
/// Centraliza tamaños, scroll physics y umbrales de “usuario prefiere mapa”.
class ClienteViajeSheetPolicy {
  ClienteViajeSheetPolicy._();

  /// Mínimo colapsado (mapa grande).
  static const double kMinNormal = 0.22;

  /// Mínimo en viajes multiparada.
  static const double kMinMultiparada = 0.30;

  /// Altura inicial en **todas** las fases (espera, pickup, PIN, en curso).
  static const double kInicialFase = 0.48;

  /// Alias históricos (misma política).
  static const double kPickupCompact = kInicialFase;
  static const double kAbordoInicial = kInicialFase;
  static const double kEnCursoInicial = kInicialFase;
  static const double kEsperaConductor = kInicialFase;

  /// Tope al desplegar todo el contenido (snaps; no es el initial).
  static const double kContenidoExpandido = 0.82;

  static const double kMax = 0.97;

  /// Por debajo de esto consideramos que el usuario quiere ver más mapa.
  static const double kUmbralPrefiereMapa = 0.30;

  static const Duration kSnapDuration = Duration(milliseconds: 280);
  static const Duration kAnimDuration = kSnapDuration;
  static const Curve kAnimCurve = Curves.easeOutCubic;

  static const int kExpandMaxReintentos = 18;

  /// Zoom inicial del mapa en viaje cliente (calles legibles).
  static const double kMapInitialZoom = 15.5;

  /// Insets horizontales del encuadre en mapa nativo.
  static const double kMapHorizontalInset = 32;

  /// Margen superior: status bar + barra / banners del viaje.
  static const double kMapTopChrome = 56;

  /// Banner naranja de orientación (PIN / instrucciones).
  static const double kMapOrientacionBanner = 52;

  /// Reserva inferior del mapa (visible sobre el sheet; no igual al sheet si este está más alto).
  static const double kMapBottomPaddingFactor = 0.40;

  /// Sheet inicial en fase PIN+a bordo: un poco más alto para ver método de pago sin subir al máximo.
  static const double kAbordoSheetInicial = 0.58;

  /// Reserva vertical del mapa cuando [ClienteAbordoPinHeroBar] está visible.
  static const double kAbordoPinHeroChrome = 200;

  /// Zona extra de agarre del handle (px) hacia el mapa.
  static const double kHandleDragOvershoot = 22;

  /// Scroll enlazado al [DraggableScrollableSheet] (misma política que taxista).
  static const ScrollPhysics scrollPhysics = AlwaysScrollableScrollPhysics(
    parent: ClampingScrollPhysics(),
  );

  /// Reserva de mapa para centrar ruta y conductor en la franja visible.
  static EdgeInsets googlePaddingForViajeCliente(
    BuildContext context, {
    bool reservarHeroAbordoPin = false,
  }) {
    final Size size = MediaQuery.sizeOf(context);
    final double hero =
        reservarHeroAbordoPin ? kAbordoPinHeroChrome : 0;
    final double top = MediaQuery.paddingOf(context).top +
        kMapTopChrome +
        kMapOrientacionBanner +
        hero;
    return EdgeInsets.only(
      top: top,
      bottom: size.height * kMapBottomPaddingFactor,
      left: kMapHorizontalInset,
      right: kMapHorizontalInset,
    );
  }

  /// Padding uniforme para [RaiMapPresentation.fitBounds] acorde al sheet.
  static double mapFitBoundsPaddingPx(BuildContext context) {
    final double h = MediaQuery.sizeOf(context).height;
    return h * kMapBottomPaddingFactor + kMapOrientacionBanner + 56;
  }

  /// Tamaño por debajo del inicial + tolerancia → bloquear auto-expand.
  static bool usuarioPrefiereMapaPorTamano(double size) =>
      size <= kInicialFase + 0.06;

  /// Snap graduado: varios escalones para arrastre suave.
  static List<double> snapSizes({
    required double minSize,
    required List<double> hitos,
    double max = kMax,
  }) {
    final Set<double> unicos = <double>{minSize, max};
    for (final double h in hitos) {
      unicos.add(h.clamp(minSize, max));
    }
    final List<double> orden = unicos.toList()..sort();
    final List<double> graduado = <double>[];
    for (int i = 0; i < orden.length; i++) {
      graduado.add(orden[i]);
      if (i < orden.length - 1) {
        final double a = orden[i];
        final double b = orden[i + 1];
        if (b - a > 0.11) {
          graduado.add(double.parse(((a + b) / 2).toStringAsFixed(3)));
        }
      }
    }
    return graduado.toSet().toList()..sort();
  }
}
