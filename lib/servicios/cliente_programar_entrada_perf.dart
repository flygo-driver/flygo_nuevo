import 'package:flutter/foundation.dart';

/// Tiempos Home → abrir [ProgramarViaje] (debug; filtrá `PROGRAMAR_PERF` en logcat).
abstract final class ClienteProgramarEntradaPerf {
  ClienteProgramarEntradaPerf._();

  static final Stopwatch _sw = Stopwatch();
  static int _ultimoMs = 0;
  static bool _activo = false;

  static void iniciar() {
    if (!kDebugMode) return;
    _sw
      ..reset()
      ..start();
    _ultimoMs = 0;
    _activo = true;
    debugPrint('[PROGRAMAR_PERF] ▶ tap pedir/programar');
  }

  static void marca(String etapa) {
    if (!kDebugMode || !_activo) return;
    final int total = _sw.elapsedMilliseconds;
    final int delta = total - _ultimoMs;
    _ultimoMs = total;
    debugPrint('[PROGRAMAR_PERF]   $etapa +${delta}ms (Σ ${total}ms)');
  }

  static void cerrar({String? nota}) {
    if (!kDebugMode || !_activo) return;
    _activo = false;
    final int total = _sw.elapsedMilliseconds;
    debugPrint(
      '[PROGRAMAR_PERF] ◼ fin Σ ${total}ms'
      '${nota != null && nota.isNotEmpty ? ' — $nota' : ''}',
    );
    _sw.stop();
  }
}