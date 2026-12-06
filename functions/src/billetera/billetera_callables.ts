import { HttpsError, onCall } from "firebase-functions/v2/https";

import { solicitarRetiro } from "./billetera_service.js";

export const solicitarRetiroBilleteraV2 = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "Inicia sesión para solicitar retiro.");
  }
  const uid = request.auth.uid.trim();
  const data = request.data ?? {};
  const rawSolicitado = data.montoSolicitado ?? data.monto;
  const montoSolicitado =
    typeof rawSolicitado === "number" ? rawSolicitado : Number(rawSolicitado);
  if (!Number.isFinite(montoSolicitado) || montoSolicitado <= 0) {
    throw new HttpsError("invalid-argument", "Monto inválido.");
  }

  try {
    const resultado = await solicitarRetiro(uid, montoSolicitado);
    return { ok: true, ...resultado };
  } catch (e) {
    const code = String(e instanceof Error ? e.message : e);
    if (code === "datos_bancarios_incompletos") {
      throw new HttpsError(
        "failed-precondition",
        "Completá tus datos bancarios antes de retirar.",
      );
    }
    if (code === "retiro_minimo") {
      throw new HttpsError(
        "failed-precondition",
        "El retiro mínimo es RD$500.",
      );
    }
    if (code === "saldo_insuficiente" || code === "saldo_tarjeta_insuficiente") {
      throw new HttpsError(
        "failed-precondition",
        "El monto supera tu saldo disponible para retiro.",
      );
    }
    if (code === "monto_invalido") {
      throw new HttpsError("invalid-argument", "Monto inválido.");
    }
    throw new HttpsError("internal", "No se pudo registrar el retiro.");
  }
});
