import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { pronesoftRuntimeSecrets } from "../facturacion/pronesoft_secrets.js";
import {
  ejecutarEmisionFiscalPoolReservaSiAplica,
  reservaEstaPagada,
} from "./fiscal_pool_reserva_emit.js";
import type { AnyMap } from "./types.js";

const db = () => getFirestore();

async function assertAdmin(uid: string): Promise<void> {
  const u = await db().collection("usuarios").doc(uid).get();
  const rol = String((u.data() ?? {}).rol ?? "").trim().toLowerCase();
  if (rol !== "admin" && u.data()?.isAdmin !== true) {
    const r = await db().collection("roles").doc(uid).get();
    const r2 = String((r.data() ?? {}).rol ?? "").trim().toLowerCase();
    if (r2 !== "admin") {
      throw new HttpsError("permission-denied", "Solo admin");
    }
  }
}

/** Admin: reemisión manual e-CF reserva gira (idempotente si ya hay encf). */
export const adminReemitirFiscalPoolReserva = onCall(
  { secrets: pronesoftRuntimeSecrets },
  async (request) => {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
    await assertAdmin(request.auth.uid);

    const poolId =
      typeof request.data?.poolId === "string" ? request.data.poolId.trim() : "";
    const reservaId =
      typeof request.data?.reservaId === "string" ? request.data.reservaId.trim() : "";
    if (!poolId || !reservaId) {
      throw new HttpsError("invalid-argument", "Faltan poolId o reservaId");
    }

    const ref = db()
      .collection("viajes_pool")
      .doc(poolId)
      .collection("reservas")
      .doc(reservaId);
    const snap = await ref.get();
    if (!snap.exists) throw new HttpsError("not-found", "Reserva no encontrada");
    const data = (snap.data() ?? {}) as AnyMap;
    if (!reservaEstaPagada(data)) {
      throw new HttpsError("failed-precondition", "La reserva no está pagada");
    }

    const encf = String(data.encf ?? "").trim();
    if (encf) {
      return {
        ok: true,
        yaEmitido: true,
        poolId,
        reservaId,
        encf,
        urlPdf: String(data.urlPdf ?? ""),
      };
    }

    await ref.set(
      {
        fiscalV2Procesado: false,
        fiscalV2UltimoIntento: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );

    const res = await ejecutarEmisionFiscalPoolReservaSiAplica(poolId, reservaId, {
      origen: "manual",
      forzarManual: true,
    });

    const after = ((await ref.get()).data() ?? {}) as AnyMap;

    return {
      ok: res.emitido,
      emitido: res.emitido,
      poolId,
      reservaId,
      encf: String(after.encf ?? ""),
      urlPdf: String(after.urlPdf ?? ""),
      fiscalV2Error: after.fiscalV2Error === true,
      fiscalV2ErrorMensaje: String(after.fiscalV2ErrorMensaje ?? ""),
      fiscalV2Intentos: Number(after.fiscalV2Intentos ?? 0),
    };
  },
);