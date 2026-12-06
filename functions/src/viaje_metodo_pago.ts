/**
 * Cliente: elige o cambia método de pago durante el viaje (no al programar).
 */
import {
  FieldValue,
  getFirestore,
  type DocumentReference,
  type DocumentSnapshot,
} from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { logger } from "firebase-functions";

import { metodoPagoNormalizadoDesde } from "./liquidacion_semanal_viaje.js";

type AnyMap = Record<string, unknown>;

function metodoLabel(metodoRaw: string): string {
  if (metodoRaw === "efectivo") return "Efectivo";
  if (metodoRaw === "tarjeta") return "Tarjeta";
  return "Transferencia";
}

function metodoEsTarjeta(metodoPago: unknown): boolean {
  const m = String(metodoPago ?? "").toLowerCase();
  return m.includes("tarjeta") || m.includes("card");
}

function viajeTarjetaSinCobrar(d: AnyMap): boolean {
  const ep = String(d.estadoPago ?? "").trim().toLowerCase();
  const paymentObj = (d.payment ?? {}) as AnyMap;
  const ps = String(paymentObj.status ?? "").trim().toLowerCase();
  return ep !== "verificado" && ps !== "captured";
}

export function normalizeEstadoViajeDoc(raw: unknown): string {
  const s = String(raw ?? "").trim().toLowerCase().replace(/\s+/g, "_");
  if (s === "asignado") return "aceptado";
  if (s === "encurso" || s === "en_curso" || s === "en_curzo") return "en_curso";
  if (
    s === "a_bordo" ||
    s === "abordo" ||
    s === "a_bordo_pickup" ||
    s === "cliente_a_bordo"
  ) {
    return "a_bordo";
  }
  if (
    s === "en_camino_pickup" ||
    s === "en_camino" ||
    s === "encaminopickup" ||
    s === "encamino_pickup" ||
    s === "encamino"
  ) {
    return "en_camino_pickup";
  }
  if (s === "finalizado" || s === "completado") return "completado";
  if (s === "cancelado" || s === "cancelled") return "cancelado";
  return s;
}

/**
 * Debe coincidir con `_mostrarSelectorMetodoPagoCliente` en la app: si la UI
 * ofrece el cambio y el servidor lo rechaza, el cliente ve que su elección
 * "vuelve atrás" sola. Quien llama ya exigió conductor asignado.
 */
/** Viaje ya cerrado en servidor (flag, estado o marca de finalización). */
export function viajeCerradoParaCobro(d: AnyMap): boolean {
  const estadoNorm = normalizeEstadoViajeDoc(d.estado);
  return (
    d.completado === true ||
    estadoNorm === "completado" ||
    d.finalizadoEn != null ||
    d.completadoEn != null
  );
}

function paymentStatusNorm(d: AnyMap): string {
  const paymentObj = (d.payment ?? {}) as AnyMap;
  return String(paymentObj.status ?? "").trim().toLowerCase();
}

/**
 * Comprobante post-cierre: cobro aún abierto (tarjeta sin captura o transfer sin validar).
 */
export function cobroPermiteCambioMetodoPostCierre(d: AnyMap): boolean {
  if (!viajeCerradoParaCobro(d)) return false;
  if (String(d.tipoServicio ?? "").trim().toLowerCase() === "corporativo") {
    return false;
  }
  const ep = String(d.estadoPago ?? "").trim().toLowerCase();
  if (metodoEsTarjeta(d.metodoPago)) {
    if (viajeTarjetaSinCobrar(d)) return true;
    if (d.cobroClientePendiente === true) return true;
    const ps = paymentStatusNorm(d);
    if (ps === "failed" || ps === "declined" || ps === "superseded") {
      return true;
    }
    if (ep !== "verificado") return true;
    return false;
  }
  const met = metodoPagoNormalizadoDesde(d);
  if (met === "transferencia") {
    if (d.transferenciaConfirmada === true) return false;
    return ep !== "verificado";
  }
  if (met === "efectivo") {
    if (ep === "pagado" || ep === "verificado" || d.pagoEfectivoConfirmadoPorTaxista === true) {
      return false;
    }
    return true;
  }
  return false;
}

export function estadoPermiteCambioMetodoPago(
  estadoNorm: string,
  completado: boolean,
  aceptado = false,
): boolean {
  if (completado || estadoNorm === "completado") return false;
  if (
    estadoNorm === "cancelado" ||
    estadoNorm === "cancelled" ||
    estadoNorm === "rechazado"
  ) {
    return false;
  }
  // Turismo / asignación por administración dejan el doc en `pendiente_admin`
  // con `aceptado: true`: para la app y para el cobro ese viaje ya está activo.
  if (aceptado) return true;
  return (
    estadoNorm === "aceptado" ||
    estadoNorm === "en_camino_pickup" ||
    estadoNorm === "a_bordo" ||
    estadoNorm === "en_curso"
  );
}

function bolaIdDesdeViajeDoc(v: AnyMap): string {
  if (String(v.tipoServicio ?? "").trim() !== "bola_ahorro") return "";
  return String(v.bolaPuebloId ?? v.bolaId ?? "").trim();
}

export const actualizarMetodoPagoViaje = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }

  const viajeId = String(request.data?.viajeId ?? "").trim();
  const metodoRaw = String(request.data?.metodoPago ?? "").trim().toLowerCase();
  if (!viajeId) {
    throw new HttpsError("invalid-argument", "Falta viajeId.");
  }
  if (metodoRaw !== "efectivo" && metodoRaw !== "transferencia" && metodoRaw !== "tarjeta") {
    throw new HttpsError("invalid-argument", "Método de pago inválido.");
  }
  const db = getFirestore();
  const viajeRef = db.collection("viajes").doc(viajeId);
  const snap = await viajeRef.get();
  if (!snap.exists) {
    throw new HttpsError("not-found", "Viaje no encontrado.");
  }
  const d = (snap.data() ?? {}) as AnyMap;

  const uidCliente = String(d.uidCliente ?? d.clienteId ?? "").trim();
  if (uidCliente !== uid) {
    throw new HttpsError("permission-denied", "No autorizado para este viaje.");
  }

  const tipoSrv = String(d.tipoServicio ?? "").trim().toLowerCase();
  if (tipoSrv === "corporativo") {
    throw new HttpsError(
      "failed-precondition",
      "Los viajes corporativos no usan este flujo de pago.",
    );
  }

  const uidTaxista = String(d.uidTaxista ?? d.taxistaId ?? "").trim();
  if (!uidTaxista) {
    throw new HttpsError("failed-precondition", "Aún no hay conductor asignado.");
  }

  const completado = d.completado === true;
  const estadoNorm = normalizeEstadoViajeDoc(d.estado);
  if (
    !estadoPermiteCambioMetodoPago(estadoNorm, completado, d.aceptado === true) &&
    !cobroPermiteCambioMetodoPostCierre(d)
  ) {
    throw new HttpsError(
      "failed-precondition",
      "El cobro ya está cerrado o el viaje no permite cambiar el método de pago.",
    );
  }

  const metodoViaje = metodoLabel(metodoRaw);
  const metodoActual = metodoPagoNormalizadoDesde(d);
  const yaEnMetodo = metodoActual === metodoRaw;
  // Docs viejos pueden traer `metodoPago` y `metodoPagoNormalizado` en desacuerdo:
  // ahí hay que reescribir igual, o el cliente elige y nada cambia.
  if (yaEnMetodo && String(d.metodoPago ?? "").trim() === metodoViaje) {
    return { ok: true, viajeId, metodoPago: metodoViaje, sinCambios: true };
  }

  if (metodoEsTarjeta(d.metodoPago) && !viajeTarjetaSinCobrar(d)) {
    if (yaEnMetodo) {
      return { ok: true, viajeId, metodoPago: metodoViaje, sinCambios: true };
    }
    throw new HttpsError("failed-precondition", "La tarjeta ya fue cobrada.");
  }

  const now = FieldValue.serverTimestamp();

  try {
    await db.runTransaction(async (tx) => {
      const vSnap = await tx.get(viajeRef);
      if (!vSnap.exists) {
        throw new Error("TX_NOT_FOUND");
      }
      const v = (vSnap.data() ?? {}) as AnyMap;

      const uidCliTx = String(v.uidCliente ?? v.clienteId ?? "").trim();
      if (uidCliTx !== uid) {
        throw new Error("TX_PERMISSION");
      }
      if (metodoEsTarjeta(v.metodoPago) && !viajeTarjetaSinCobrar(v)) {
        throw new Error("TX_TARJETA_COBRADA");
      }

      const saleDeTarjetaSinCobrar =
        metodoEsTarjeta(v.metodoPago) &&
        metodoRaw !== "tarjeta" &&
        viajeTarjetaSinCobrar(v);

      const pagoAzulId = String(v.pagoAzulId ?? `azul_${viajeId}`).trim();
      const pagoRef = db.collection("pagos_azul").doc(pagoAzulId);
      const pSnap = saleDeTarjetaSinCobrar ? await tx.get(pagoRef) : null;

      let uSnap: DocumentSnapshot | null = null;
      let userRef: DocumentReference | null = null;
      if (saleDeTarjetaSinCobrar && uidCliTx && v.cobroClientePendiente === true) {
        userRef = db.collection("usuarios").doc(uidCliTx);
        uSnap = await tx.get(userRef);
      }

      const patch: AnyMap = {
        metodoPago: metodoViaje,
        metodoPagoNormalizado: metodoRaw,
        metodoPagoUpdatedBy: uid,
        metodoPagoUpdatedAt: now,
        estadoPago: "pendiente",
        updatedAt: now,
        actualizadoEn: now,
      };

      if (metodoRaw !== "transferencia") {
        patch.transferenciaConfirmada = false;
      }

      if (saleDeTarjetaSinCobrar) {
        patch.metodoPagoAnterior = "tarjeta";
        if (metodoRaw === "efectivo") {
          patch.tarjetaCambioEfectivoEn = now;
          patch["payment.provider"] = "cash";
          patch["payment.status"] = "superseded";
        } else if (metodoRaw === "transferencia") {
          patch["payment.provider"] = "transfer";
          patch["payment.status"] = "pending_transfer_proof";
        }
        patch["payment.supersededByEfectivo"] = metodoRaw === "efectivo";
        patch["payment.supersededAt"] = now;
        patch["payment.updatedAt"] = now;
        patch.cobroClientePendiente = false;
        patch.cobroClienteEstado = "regularizado";
      }

      if (pSnap?.exists) {
        tx.update(pagoRef, {
          estado: "failed",
          supersededByEfectivo: metodoRaw === "efectivo",
          supersededAt: now,
          lastError:
            metodoRaw === "efectivo"
              ? "Cliente cambió a pago en efectivo"
              : "Cliente cambió método de pago",
          updatedAt: now,
        });
      }

      tx.update(viajeRef, patch);

      if (userRef && uSnap) {
        const u = (uSnap.data() ?? {}) as AnyMap;
        const montoDeuda =
          typeof v.cobroClienteMontoRd === "number" &&
          Number.isFinite(v.cobroClienteMontoRd)
            ? Number(v.cobroClienteMontoRd)
            : 0;
        const deudaActual =
          typeof u.deudaViajesClienteRd === "number" &&
          Number.isFinite(u.deudaViajesClienteRd)
            ? Number(u.deudaViajesClienteRd)
            : 0;
        const nuevaDeuda =
          montoDeuda > 0 ? Math.max(0, deudaActual - montoDeuda) : 0;
        tx.set(
          userRef,
          {
            tieneCobroViajePendiente: false,
            deudaViajesClienteRd: nuevaDeuda,
            updatedAt: now,
          },
          { merge: true },
        );
      }

      const bolaId = bolaIdDesdeViajeDoc(v);
      if (bolaId) {
        tx.set(
          db.collection("bolas_pueblo").doc(bolaId),
          {
            metodoPago: metodoRaw,
            metodoPagoUpdatedBy: uid,
            metodoPagoUpdatedAt: now,
            updatedAt: now,
          },
          { merge: true },
        );
      }
    });
  } catch (e) {
    if (e instanceof HttpsError) throw e;
    const msg = e instanceof Error ? e.message : String(e);
    logger.error("[actualizarMetodoPagoViaje] error", { viajeId, metodoRaw, msg, e });
    if (msg === "TX_NOT_FOUND") {
      throw new HttpsError("not-found", "Viaje no encontrado.");
    }
    if (msg === "TX_PERMISSION") {
      throw new HttpsError("permission-denied", "No autorizado para este viaje.");
    }
    if (msg === "TX_TARJETA_COBRADA") {
      throw new HttpsError("failed-precondition", "La tarjeta ya fue cobrada.");
    }
    throw new HttpsError(
      "internal",
      "No se pudo cambiar el método de pago. Probá de nuevo en unos segundos.",
    );
  }

  logger.info("[actualizarMetodoPagoViaje] ok", { viajeId, metodoRaw, uid });
  return { ok: true, viajeId, metodoPago: metodoViaje };
});
