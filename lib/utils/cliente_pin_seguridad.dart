import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flygo_nuevo/utils/viaje_codigo_verificacion_helper.dart';

/// PIN de abordaje **fijo por cliente** (misma lógica que Cloud Functions).
///
/// No reemplaza PIN corporativo ni renovaciones del taxista (`issueBoardingPin`).
abstract final class ClientePinSeguridad {
  ClientePinSeguridad._();

  static const String campoUsuario = 'pinAbordajeSeguridad';

  /// Mismo algoritmo que `functions/src/cliente_pin_seguridad.ts`.
  static String pinDeterministicoDesdeUid(String uid) {
    final String u = uid.trim();
    if (u.isEmpty) {
      return ViajeCodigoVerificacionHelper.generarPinSeisDigitos();
    }
    final Digest digest = sha256.convert(utf8.encode(u));
    final List<int> bytes = digest.bytes;
    final int n = (bytes[0] << 24) |
        (bytes[1] << 16) |
        (bytes[2] << 8) |
        bytes[3];
    return (100000 + (n & 0x7fffffff) % 900000).toString();
  }

  /// Prioriza el PIN persistido en `usuarios`; si no hay, deriva del uid.
  static String resolverPin({
    required String uidCliente,
    Map<String, dynamic>? userData,
  }) {
    final String fromUser = ViajeCodigoVerificacionHelper.soloDigitos(
      userData?[campoUsuario]?.toString(),
    );
    if (fromUser.length == 6) return fromUser;
    return pinDeterministicoDesdeUid(uidCliente);
  }
}