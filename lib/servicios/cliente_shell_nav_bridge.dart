import 'package:flutter/material.dart';

/// Puente para limpiar navigators anidados del [ClienteShell] desde servicios.
class ClienteShellNavBridge {
  ClienteShellNavBridge._();

  static void Function()? _popAllTabRoutes;
  static void Function()? _resetInicioTabAlHome;
  static Future<Object?> Function(Widget page)? _pushOnInicioTab;
  static void Function(bool mostrar)? _setViajeActivoShell;

  static void bind({
    required void Function() popAllTabRoutes,
    void Function()? resetInicioTabAlHome,
    Future<Object?> Function(Widget page)? pushOnInicioTab,
    void Function(bool mostrar)? setViajeActivoShell,
  }) {
    _popAllTabRoutes = popAllTabRoutes;
    _resetInicioTabAlHome = resetInicioTabAlHome;
    _pushOnInicioTab = pushOnInicioTab;
    _setViajeActivoShell = setViajeActivoShell;
  }

  static void unbind() {
    _popAllTabRoutes = null;
    _resetInicioTabAlHome = null;
    _pushOnInicioTab = null;
    _setViajeActivoShell = null;
  }

  /// Fuerza pantalla viaje en curso en [ClienteShell] (tras confirmar cotización).
  static void mostrarViajeEnCursoEnShell() {
    _setViajeActivoShell?.call(true);
  }

  /// Fuerza home con tabs (reserva programada lejana, volver al inicio).
  static void ocultarViajeEnCursoEnShell() {
    _setViajeActivoShell?.call(false);
  }

  /// Cierra rutas apiladas en cada tab (p. ej. «Conductores en ruta»).
  static void popAllTabRoutes() => _popAllTabRoutes?.call();

  /// Restaura el tab Inicio cuando la reserva programada quedó como única ruta.
  static void resetInicioTabAlHome() => _resetInicioTabAlHome?.call();

  /// Apila una pantalla en el tab Inicio (mantiene la barra inferior del shell).
  static Future<T?> pushOnInicioTab<T>(Widget page) async {
    final Future<Object?> Function(Widget page)? push = _pushOnInicioTab;
    if (push == null) return null;
    final Object? result = await push(page);
    return result is T ? result : null;
  }

  static bool get canPushOnInicioTab => _pushOnInicioTab != null;
}
