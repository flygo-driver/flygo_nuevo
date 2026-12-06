/// Bola Ahorro: bolaId pendiente al abrir app desde push FCM.
abstract final class BolaPushDeepLink {
  static String? _pendingBolaId;

  static void enqueueBola(String bolaId) {
    final id = bolaId.trim();
    if (id.isEmpty) return;
    _pendingBolaId = id;
  }

  static String? takePendingBolaId() {
    final id = _pendingBolaId;
    _pendingBolaId = null;
    return id;
  }

  static String? get pendingBolaId => _pendingBolaId;
}