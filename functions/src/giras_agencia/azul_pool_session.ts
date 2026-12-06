/**
 * Callables AZUL — sesión de pago reserva pool/gira.
 */
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { logger } from "firebase-functions";

import { readAzulRuntimeConfig } from "../azul.js";
import { azulRuntimeSecrets } from "../azul_secrets.js";
import { buildAzulPaymentLaunchUrl } from "../azul_payment_page.js";
import {
  normalizarEstadoAzul,
  sesionAzulReutilizable,
} from "../azul_webhook_logic.js";
import { precioCentsPoolReserva } from "../pool_finance.js";
import {
  isGirasAgenciaPagosV2Enabled,
  isPoolPagoTarjetaAzulHabilitado,
} from "./agencia_comision_config.js";
import {
  aplicarCapturaAzulPoolReserva,
  assertPoolPagoTarjetaAzulActivo,
  buscarPagoAzulGiraPorOrderId,
} from "./azul_pool_captura.js";
import {
  azulOrderIdGiraDebeRegenerarse,
  buildAzulOrderIdPoolReserva,
  pagoAzulGiraDocId,
} from "./azul_order_ids.js";
import type { AnyMap } from "./types.js";

const db = () => getFirestore();

function paymentUrlsForPool(
  azulOrderId: string,
  azul: ReturnType<typeof readAzulRuntimeConfig>,
): {
  paymentPageUrl: string;
  paymentLaunchUrl: string;
} {
  if (!azulOrderId) return { paymentPageUrl: "", paymentLaunchUrl: "" };
  // Siempre auto-POST firmado vía Cloud Functions (nunca ?order= directo a AZUL).
  if (!azul.configured || !azul.storeId) {
    return { paymentPageUrl: "", paymentLaunchUrl: "" };
  }
  const launch = buildAzulPaymentLaunchUrl(azulOrderId);
  return { paymentPageUrl: launch, paymentLaunchUrl: launch };
}

function normalizeRole(raw: unknown): string {
  const r = String(raw ?? "").trim().toLowerCase();
  return r === "administrador" ? "admin" : r;
}

async function getRole(uid: string): Promise<string> {
  const u = await db().collection("usuarios").doc(uid).get();
  const r1 = normalizeRole((u.data() as AnyMap | undefined)?.rol);
  if (r1) return r1;
  const r = await db().collection("roles").doc(uid).get();
  return normalizeRole((r.data() as AnyMap | undefined)?.rol);
}

/** Cliente: inicia pago AZUL para reserva pool/gira. */
export const azulCreatePoolReservaPaymentSession = onCall(
  { secrets: azulRuntimeSecrets },
  async (request) => {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
    const uid = request.auth.uid;

    const tarjetaOn = await isPoolPagoTarjetaAzulHabilitado();
    if (!tarjetaOn) {
      return {
        ok: true,
        omitido: true,
        motivo: "poolPagoTarjetaAzulHabilitado=false",
        wired: true,
      };
    }

    const poolId = typeof request.data?.poolId === "string" ? request.data.poolId.trim() : "";
    const reservaId =
      typeof request.data?.reservaId === "string" ? request.data.reservaId.trim() : "";
    if (!poolId || !reservaId) {
      throw new HttpsError("invalid-argument", "Faltan poolId o reservaId");
    }

    const poolRef = db().collection("viajes_pool").doc(poolId);
    const resRef = poolRef.collection("reservas").doc(reservaId);
    const [poolSnap, resSnap] = await Promise.all([poolRef.get(), resRef.get()]);
    if (!poolSnap.exists) throw new HttpsError("not-found", "Pool no existe");
    if (!resSnap.exists) throw new HttpsError("not-found", "Reserva no encontrada");

    const pool = (poolSnap.data() ?? {}) as AnyMap;
    const res = (resSnap.data() ?? {}) as AnyMap;

    const agenciaV2 = await isGirasAgenciaPagosV2Enabled();
    if (!agenciaV2 || pool.girasAgenciaPagosV2 !== true) {
      throw new HttpsError("failed-precondition", "Esta salida no usa pagos agencia V2");
    }
    if (String(pool.recaudoModelo ?? "").trim().toLowerCase() !== "central") {
      throw new HttpsError("failed-precondition", "Tarjeta solo con recaudo central RAI");
    }
    if (String(res.uidCliente ?? "").trim() !== uid) {
      throw new HttpsError("permission-denied", "No eres dueño de la reserva");
    }
    if (String(res.estado ?? "").toLowerCase() !== "reservado") {
      throw new HttpsError("failed-precondition", "La reserva no está activa");
    }
    if (String(res.metodoPago ?? "").toLowerCase() !== "tarjeta") {
      throw new HttpsError("failed-precondition", "La reserva no es método tarjeta");
    }

    const azul = readAzulRuntimeConfig();
    if (!azul.configured) {
      throw new HttpsError(
        "failed-precondition",
        "AZUL_NOT_CONFIGURED: configure AZUL_STORE_ID y AZUL_AUTH_KEY.",
      );
    }

    const montoCents = precioCentsPoolReserva(res);
    if (montoCents <= 0) {
      throw new HttpsError("failed-precondition", "Monto de la reserva inválido");
    }

    const pagoAzulId = pagoAzulGiraDocId(poolId, reservaId);
    const pagoRef = db().collection("pagos_azul_gira").doc(pagoAzulId);
    const existingPago = await pagoRef.get();
    if (existingPago.exists) {
      const p = (existingPago.data() ?? {}) as AnyMap;
      const captured = normalizarEstadoAzul(p.estado) === "captured";
      if (captured) {
        return { ok: true, alreadyPaid: true, poolId, reservaId, pagoAzulId };
      }
      if (sesionAzulReutilizable(p.estado)) {
        let azulOrderId = String(p.azulOrderId ?? "").trim();
        if (azulOrderId && !azulOrderIdGiraDebeRegenerarse(azulOrderId)) {
          const urls = paymentUrlsForPool(azulOrderId, azul);
          return {
            ok: true,
            wired: true,
            reused: true,
            poolId,
            reservaId,
            pagoAzulId,
            azulOrderId,
            montoCents: Number(p.montoCents ?? montoCents),
            paymentPageUrl: urls.paymentPageUrl,
            paymentLaunchUrl: urls.paymentLaunchUrl,
            useStub: azul.useStub,
          };
        }
      }
    }

    const now = FieldValue.serverTimestamp();
    const azulOrderId = buildAzulOrderIdPoolReserva(poolId, reservaId, montoCents, azul.useStub);
    const urls = paymentUrlsForPool(azulOrderId, azul);
    const ownerTaxistaId = String(pool.ownerTaxistaId ?? "").trim();

    await db().runTransaction(async (tx) => {
      tx.set(
        pagoRef,
        {
          dominio: "pool_reserva",
          poolId,
          reservaId,
          uidCliente: uid,
          ownerTaxistaId,
          agenciaId: ownerTaxistaId,
          azulOrderId,
          montoCents,
          moneda: "DOP",
          estado: "pending",
          environment: azul.environment,
          provider: "azul",
          wiredStub: azul.useStub,
          createdAt: now,
          updatedAt: now,
        },
        { merge: true },
      );
      tx.update(resRef, {
        pagoAzulGiraId: pagoAzulId,
        azulOrderId,
        updatedAt: now,
      });
    });

    logger.info("[azulCreatePoolReservaPaymentSession]", { uid, poolId, reservaId, azulOrderId });

    return {
      ok: true,
      wired: true,
      poolId,
      reservaId,
      pagoAzulId,
      azulOrderId,
      montoCents,
      paymentPageUrl: urls.paymentPageUrl,
      paymentLaunchUrl: urls.paymentLaunchUrl,
      useStub: azul.useStub,
      message: azul.useStub
        ? "Sesión stub AZUL gira (staging)."
        : "Abrí el navegador para pagar tu asiento con tarjeta.",
    };
  },
);

/** Cliente: reconcilia pago AZUL al volver a la app. */
export const azulVerifyPoolReservaPayment = onCall(
  { secrets: azulRuntimeSecrets },
  async (request) => {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
    const uid = request.auth.uid;

    const poolId = typeof request.data?.poolId === "string" ? request.data.poolId.trim() : "";
    const reservaId =
      typeof request.data?.reservaId === "string" ? request.data.reservaId.trim() : "";
    if (!poolId || !reservaId) {
      throw new HttpsError("invalid-argument", "Faltan poolId o reservaId");
    }

    if (!(await isPoolPagoTarjetaAzulHabilitado())) {
      return { ok: true, omitido: true, motivo: "poolPagoTarjetaAzulHabilitado=false" };
    }

    const resRef = db()
      .collection("viajes_pool")
      .doc(poolId)
      .collection("reservas")
      .doc(reservaId);
    const resSnap = await resRef.get();
    if (!resSnap.exists) throw new HttpsError("not-found", "Reserva no encontrada");
    const res = (resSnap.data() ?? {}) as AnyMap;
    const role = await getRole(uid);
    if (role !== "admin" && String(res.uidCliente ?? "").trim() !== uid) {
      throw new HttpsError("permission-denied", "No autorizado");
    }

    const pagoAzulId = pagoAzulGiraDocId(poolId, reservaId);
    const pagoSnap = await db().collection("pagos_azul_gira").doc(pagoAzulId).get();
    const p = (pagoSnap.data() ?? {}) as AnyMap;
    const pEstado = normalizarEstadoAzul(p.estado);
    const azulOrderId = String(p.azulOrderId ?? res.azulOrderId ?? "").trim();

    let estadoReserva = String(res.estado ?? "").trim().toLowerCase();
    let reconciled = false;

    if (estadoReserva === "reservado" && pEstado === "captured") {
      try {
        await aplicarCapturaAzulPoolReserva({
          poolId,
          reservaId,
          pagoAzulId,
          azulOrderId: azulOrderId || String(p.azulOrderId ?? ""),
          actorUid: uid,
        });
        reconciled = true;
      } catch (e) {
        logger.warn("[azulVerifyPoolReservaPayment] reconcile captured→pagado falló", {
          poolId,
          reservaId,
          err: e,
        });
      }
    }

    const resFresh = await resRef.get();
    estadoReserva = String(((resFresh.data() ?? {}) as AnyMap).estado ?? estadoReserva)
      .trim()
      .toLowerCase();
    const captured = estadoReserva === "pagado";

    return {
      ok: true,
      poolId,
      reservaId,
      estado: estadoReserva,
      captured,
      reconciled,
      pagoEstado: String(p.estado ?? "unknown"),
      pagoAzulId,
      azulOrderId: azulOrderId || String(p.azulOrderId ?? ""),
    };
  },
);

/** Staging: simula captura AZUL reserva pool (solo admin + AZUL_USE_STUB). */
export const azulSimularCapturaPoolReservaStub = onCall(
  { secrets: azulRuntimeSecrets },
  async (request) => {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
    const role = await getRole(request.auth.uid);
    if (role !== "admin") throw new HttpsError("permission-denied", "Solo admin");

    const azul = readAzulRuntimeConfig();
    if (!azul.useStub) {
      throw new HttpsError("failed-precondition", "Solo con AZUL_USE_STUB=true");
    }

    await assertPoolPagoTarjetaAzulActivo();

    const poolId = typeof request.data?.poolId === "string" ? request.data.poolId.trim() : "";
    const reservaId =
      typeof request.data?.reservaId === "string" ? request.data.reservaId.trim() : "";
    if (!poolId || !reservaId) {
      throw new HttpsError("invalid-argument", "Faltan poolId o reservaId");
    }

    const pagoAzulId = pagoAzulGiraDocId(poolId, reservaId);
    const pSnap = await db().collection("pagos_azul_gira").doc(pagoAzulId).get();
    const p = (pSnap.data() ?? {}) as AnyMap;
    const montoCents = Number(p.montoCents ?? 0);
    const azulOrderId =
      String(p.azulOrderId ?? "").trim() ||
      buildAzulOrderIdPoolReserva(poolId, reservaId, montoCents, true);

    await aplicarCapturaAzulPoolReserva({
      poolId,
      reservaId,
      pagoAzulId,
      azulOrderId,
      actorUid: request.auth.uid,
      reciboMeta: {
        authorizationCode: "OK-STUB-GIRA",
        cardBrand: "Visa",
        cardLast4: "4242",
        rrn: `STUB-GIRA-${Date.now()}`,
        responseCode: "00",
      },
    });

    return { ok: true, poolId, reservaId, estado: "pagado" };
  },
);

export { buscarPagoAzulGiraPorOrderId };