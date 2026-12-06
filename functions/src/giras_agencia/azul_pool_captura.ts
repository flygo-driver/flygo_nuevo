/**
 * Captura AZUL — reserva asiento pool/gira (recaudo RAI + wallet agencia V2).
 */
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { logger } from "firebase-functions";

import {
  debeAplicarTransicionAzul,
  normalizarEstadoAzul,
  type AzulReciboMetadatos,
} from "../azul_webhook_logic.js";
import { notifyPoolSeatEvent } from "../pool_seat_sale_notify.js";
import {
  getGirasAgenciaComisionPctCached,
  isGirasAgenciaPagosV2Enabled,
  isPoolPagoTarjetaAzulHabilitado,
} from "./agencia_comision_config.js";
import { pagoAzulGiraDocId } from "./azul_order_ids.js";
import type { AnyMap } from "./types.js";

const db = () => getFirestore();

export async function buscarPagoAzulGiraPorOrderId(azulOrderId: string): Promise<{
  pagoAzulId: string;
  data: AnyMap;
} | null> {
  const order = String(azulOrderId ?? "").trim();
  if (!order) return null;
  const q = await db()
    .collection("pagos_azul_gira")
    .where("azulOrderId", "==", order)
    .limit(1)
    .get();
  if (q.empty) return null;
  const doc = q.docs[0];
  return { pagoAzulId: doc.id, data: (doc.data() ?? {}) as AnyMap };
}

export async function assertPoolPagoTarjetaAzulActivo(): Promise<void> {
  const [v2, tarjeta] = await Promise.all([
    isGirasAgenciaPagosV2Enabled(),
    isPoolPagoTarjetaAzulHabilitado(),
  ]);
  if (!v2 || !tarjeta) {
    throw new HttpsError("failed-precondition", "pool_pago_tarjeta_azul_off");
  }
}

export async function aplicarCapturaAzulPoolReserva(input: {
  poolId: string;
  reservaId: string;
  pagoAzulId: string;
  azulOrderId: string;
  actorUid: string;
  reciboMeta?: AzulReciboMetadatos;
}): Promise<{ alreadyProcessed: boolean }> {
  await assertPoolPagoTarjetaAzulActivo();

  const pagoRef = db().collection("pagos_azul_gira").doc(input.pagoAzulId);
  let alreadyProcessed = false;

  const { ejecutarCapturaAzulPoolReservaEnTransaction, getComisionGiraPorcientoFromRemote } =
    await import("../pool_finance.js");

  const [pctRemote, agenciaPagosV2Global, pctAgencia] = await Promise.all([
    getComisionGiraPorcientoFromRemote(),
    isGirasAgenciaPagosV2Enabled(),
    getGirasAgenciaComisionPctCached(),
  ]);

  await db().runTransaction(async (tx) => {
    const pSnap = await tx.get(pagoRef);
    if (!pSnap.exists) {
      throw new HttpsError("not-found", "Pago AZUL gira no encontrado");
    }
    const p = (pSnap.data() ?? {}) as AnyMap;
    if (String(p.dominio ?? "") !== "pool_reserva") {
      throw new HttpsError("failed-precondition", "Pago AZUL no es pool_reserva");
    }
    const poolId = String(p.poolId ?? input.poolId).trim();
    const reservaId = String(p.reservaId ?? input.reservaId).trim();
    if (poolId !== input.poolId || reservaId !== input.reservaId) {
      throw new HttpsError("failed-precondition", "Pool/reserva no coincide con pago AZUL");
    }

    const out = await ejecutarCapturaAzulPoolReservaEnTransaction(
      tx,
      poolId,
      reservaId,
      input.actorUid,
      pctRemote,
      agenciaPagosV2Global,
      pctAgencia,
    );
    alreadyProcessed = out.alreadyProcessed;

    const estadoPago = normalizarEstadoAzul(p.estado);
    const trans = debeAplicarTransicionAzul(p.estado, "captured");
    const now = FieldValue.serverTimestamp();

    if (estadoPago !== "captured" && trans.aplicar) {
      const pagoPatch: AnyMap = {
        estado: "captured",
        capturedAt: now,
        updatedAt: now,
      };
      const meta = input.reciboMeta;
      if (meta?.authorizationCode) pagoPatch.authorizationCode = meta.authorizationCode;
      if (meta?.cardBrand) pagoPatch.cardBrand = meta.cardBrand;
      if (meta?.cardLast4) pagoPatch.cardLast4 = meta.cardLast4;
      if (meta?.rrn) pagoPatch.rrn = meta.rrn;
      if (meta?.responseCode) pagoPatch.responseCode = meta.responseCode;
      tx.update(pagoRef, pagoPatch);
    }

    const resRef = db()
      .collection("viajes_pool")
      .doc(poolId)
      .collection("reservas")
      .doc(reservaId);
    tx.update(resRef, {
      pagoAzulGiraId: input.pagoAzulId,
      azulOrderId: input.azulOrderId,
      updatedAt: now,
    });
  });

  if (!alreadyProcessed) {
    const resSnap = await db()
      .collection("viajes_pool")
      .doc(input.poolId)
      .collection("reservas")
      .doc(input.reservaId)
      .get();
    const resData = (resSnap.data() ?? {}) as AnyMap;
    await notifyPoolSeatEvent({
      event: "pagado",
      poolId: input.poolId,
      reservaId: input.reservaId,
      seats: Math.trunc(Number(resData.seats ?? 0)),
      clienteNombre: String(resData.clienteNombre ?? ""),
      metodoPago: "tarjeta",
    });
  }

  logger.info("[aplicarCapturaAzulPoolReserva]", {
    poolId: input.poolId,
    reservaId: input.reservaId,
    pagoAzulId: input.pagoAzulId,
    alreadyProcessed,
  });

  if (!alreadyProcessed) {
    try {
      const { ejecutarEmisionFiscalPoolReservaSiAplica } = await import(
        "./fiscal_pool_reserva_emit.js"
      );
      const fiscalRes = await ejecutarEmisionFiscalPoolReservaSiAplica(
        input.poolId,
        input.reservaId,
        { origen: "trigger" },
      );
      if (!fiscalRes.emitido) {
        const resRef = db()
          .collection("viajes_pool")
          .doc(input.poolId)
          .collection("reservas")
          .doc(input.reservaId);
        const resSnap = await resRef.get();
        const resData = (resSnap.data() ?? {}) as AnyMap;
        if (!String(resData.encf ?? "").trim()) {
          await resRef.set(
            {
              fiscalV2Error: true,
              fiscalV2ErrorMensaje:
                "Captura AZUL OK; emisión fiscal pendiente de reintento (Pronosoft).",
              fiscalV2ErrorEn: FieldValue.serverTimestamp(),
              updatedAt: FieldValue.serverTimestamp(),
            },
            { merge: true },
          );
        }
      }
    } catch (fiscalErr) {
      logger.warn("[aplicarCapturaAzulPoolReserva] fiscal reintento", {
        poolId: input.poolId,
        reservaId: input.reservaId,
        error: String(fiscalErr),
      });
      await db()
        .collection("viajes_pool")
        .doc(input.poolId)
        .collection("reservas")
        .doc(input.reservaId)
        .set(
          {
            fiscalV2Error: true,
            fiscalV2ErrorMensaje: String(fiscalErr).slice(0, 500),
            fiscalV2ErrorEn: FieldValue.serverTimestamp(),
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true },
        );
    }
  }

  return { alreadyProcessed };
}

export async function aplicarFalloAzulPoolReserva(input: {
  poolId: string;
  reservaId: string;
  pagoAzulId: string;
  azulOrderId: string;
}): Promise<void> {
  const pagoRef = db().collection("pagos_azul_gira").doc(input.pagoAzulId);
  const resRef = db()
    .collection("viajes_pool")
    .doc(input.poolId)
    .collection("reservas")
    .doc(input.reservaId);
  const now = FieldValue.serverTimestamp();

  await db().runTransaction(async (tx) => {
    const pSnap = await tx.get(pagoRef);
    const rSnap = await tx.get(resRef);
    if (!pSnap.exists || !rSnap.exists) return;

    const r = (rSnap.data() ?? {}) as AnyMap;
    if (String(r.estado ?? "").toLowerCase() === "pagado") return;

    const trans = debeAplicarTransicionAzul(pSnap.data()?.estado, "failed");
    if (trans.aplicar) {
      tx.update(pagoRef, { estado: "failed", failedAt: now, updatedAt: now });
    }
    const epc = String(r.estadoPagoCliente ?? "").trim().toLowerCase();
    if (epc === "pendiente_azul") {
      tx.update(resRef, {
        estadoPagoCliente: "pago_azul_fallido",
        updatedAt: now,
      });
    }
  });
}

export function resolverPagoAzulGiraIds(data: AnyMap | undefined, poolId: string, reservaId: string): {
  pagoAzulId: string;
  poolId: string;
  reservaId: string;
} {
  const pId = String(data?.poolId ?? poolId).trim();
  const rId = String(data?.reservaId ?? reservaId).trim();
  const pagoAzulId = String(
    data?.pagoAzulGiraId ?? pagoAzulGiraDocId(pId, rId),
  ).trim();
  return { pagoAzulId, poolId: pId, reservaId: rId };
}