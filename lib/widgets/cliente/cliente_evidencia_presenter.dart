import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/cliente/evidencia_seguridad_grabar_screen.dart';

/// Modal de evidencia (PIN visible) con fallback automático a pantalla completa.
abstract final class ClienteEvidenciaPresenter {
  ClienteEvidenciaPresenter._();

  /// Entrada desde [EvidenciaSeguridadPinButton] y demás CTAs de abordo.
  static Future<void> abrir({
    required BuildContext context,
    required String viajeId,
  }) =>
      abrirModalConFallback(context: context, viajeId: viajeId);

  /// Pantalla completa directa (soporte / si el modal ya hizo fallback).
  static Future<void> abrirPantallaCompleta({
    required BuildContext context,
    required String viajeId,
  }) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => EvidenciaSeguridadGrabarScreen(viajeId: id),
      ),
    );
  }

  /// Por defecto en viaje en curso: bottom sheet ~85 %; si init cámara falla
  /// en modal (p. ej. Moto g06), el panel dispara fallback a fullscreen.
  static Future<void> abrirModalConFallback({
    required BuildContext context,
    required String viajeId,
  }) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return;

    final NavigatorState rootNav = Navigator.of(context);
    var fallbackLanzado = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (BuildContext sheetCtx) {
        final double h = MediaQuery.sizeOf(sheetCtx).height;
        return Padding(
          padding: EdgeInsets.only(top: h * 0.12),
          child: Material(
            color: const Color(0xFF0A0A0A),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: h * 0.85,
              child: EvidenciaSeguridadGrabarPanel(
                viajeId: id,
                embebidoEnModal: true,
                onSolicitarFullscreenFallback: () {
                  if (fallbackLanzado) return;
                  fallbackLanzado = true;
                  Navigator.of(sheetCtx).pop();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    unawaited(
                      rootNav.push<bool>(
                        MaterialPageRoute<bool>(
                          fullscreenDialog: true,
                          builder: (_) =>
                              EvidenciaSeguridadGrabarScreen(viajeId: id),
                        ),
                      ),
                    );
                  });
                },
              ),
            ),
          ),
        );
      },
    );
  }
}