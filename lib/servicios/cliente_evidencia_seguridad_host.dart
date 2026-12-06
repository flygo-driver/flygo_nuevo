/// Coordinación entre viaje en curso (sync PIN / Firestore) y el modal de evidencia.
abstract final class ClienteEvidenciaSeguridadHost {
  ClienteEvidenciaSeguridadHost._();

  static int _modalAbiertos = 0;

  static bool get modalEvidenciaAbierto => _modalAbiertos > 0;

  static void marcarModalAbierto() {
    _modalAbiertos++;
  }

  static void marcarModalCerrado() {
    if (_modalAbiertos > 0) _modalAbiertos--;
  }
}