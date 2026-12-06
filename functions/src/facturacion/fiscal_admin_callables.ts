import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { logger } from "firebase-functions";

import { pronesoftRuntimeSecrets } from "./pronesoft_secrets.js";
import { emitirNotaCreditoFiscalViaje, fechaEmisionHoyRd } from "./facturacion_service.js";
import {
  ejecutarEmisionFiscalViajeSiAplica,
  pasajeroFiscalDesdeViaje,
} from "./fiscal_viaje_emit.js";
import {
  metodoPagoFiscalDesdeViaje,
  viajeEstaCompletado,
  type AnyMap,
} from "../billetera/viaje_cierre_helpers.js";

const db = () => getFirestore();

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

async function assertAdmin(uid: string): Promise<void> {
  const role = await getRole(uid);
  if (role !== "admin") throw new HttpsError("permission-denied", "Solo admin");
}

/** Admin: reemisión manual e-CF (idempotente si ya hay encf). */
export const adminReemitirFiscalViaje = onCall(
  { secrets: pronesoftRuntimeSecrets },
  async (request) => {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
    await assertAdmin(request.auth.uid);

    const viajeId =
      typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
    if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");

    const snap = await db().collection("viajes").doc(viajeId).get();
    if (!snap.exists) throw new HttpsError("not-found", "Viaje no encontrado");
    const data = (snap.data() ?? {}) as AnyMap;
    if (!viajeEstaCompletado(data)) {
      throw new HttpsError("failed-precondition", "El viaje no está completado");
    }

  const encf = String(data.encf ?? "").trim();
  if (encf) {
    return {
      ok: true,
      yaEmitido: true,
      viajeId,
      encf,
      urlPdf: String(data.urlPdf ?? ""),
    };
  }

    await db()
      .collection("viajes")
      .doc(viajeId)
      .set(
        {
          fiscalV2Procesado: false,
          fiscalV2UltimoIntento: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );

    const fresh = ((
      await db().collection("viajes").doc(viajeId).get()
    ).data() ?? {}) as AnyMap;

    const res = await ejecutarEmisionFiscalViajeSiAplica(viajeId, fresh, {
      origen: "manual",
      forzarManual: true,
    });

    const after = ((
      await db().collection("viajes").doc(viajeId).get()
    ).data() ?? {}) as AnyMap;

    return {
      ok: res.emitido,
      emitido: res.emitido,
      viajeId,
      encf: String(after.encf ?? ""),
      urlPdf: String(after.urlPdf ?? ""),
      fiscalV2Error: after.fiscalV2Error === true,
      fiscalV2ErrorMensaje: String(after.fiscalV2ErrorMensaje ?? ""),
      fiscalV2Intentos: Number(after.fiscalV2Intentos ?? 0),
    };
  },
);

/** Admin: nota de crédito E34 contra encf del viaje. */
export const adminEmitirNotaCreditoViaje = onCall(
  { secrets: pronesoftRuntimeSecrets },
  async (request) => {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
    const actor = request.auth.uid;
    await assertAdmin(actor);

    const viajeId =
      typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
    const motivo =
      typeof request.data?.motivo === "string" ? request.data.motivo.trim() : "";
    const montoReembolsoRaw = request.data?.montoReembolso;

    if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");

    const snap = await db().collection("viajes").doc(viajeId).get();
    if (!snap.exists) throw new HttpsError("not-found", "Viaje no encontrado");
    const data = (snap.data() ?? {}) as AnyMap;

    const encfOriginal = String(data.encf ?? "").trim();
    if (!encfOriginal) {
      throw new HttpsError("failed-precondition", "El viaje no tiene e-NCF emitido");
    }
    if (String(data.notaCreditoEncf ?? "").trim()) {
      throw new HttpsError("failed-precondition", "Ya existe nota de crédito para este viaje");
    }

    const comisionApp = Number(
      data.fiscalV2ComisionApp ?? montoReembolsoRaw ?? 0,
    );
    const itbis = Number(data.fiscalV2Itbis ?? comisionApp * 0.18);
    if (!Number.isFinite(comisionApp) || comisionApp <= 0) {
      throw new HttpsError("failed-precondition", "Monto comisión inválido para NC");
    }

    const metodo = metodoPagoFiscalDesdeViaje(data);
    if (!metodo) {
      throw new HttpsError("failed-precondition", "Método de pago no mapeable");
    }

    const pasajero = await pasajeroFiscalDesdeViaje(viajeId, data);
    const fecha = fechaEmisionHoyRd();

    const factura = await emitirNotaCreditoFiscalViaje({
      encfOriginal,
      motivo: motivo || "Reembolso administrativo RAI DRIVER",
      comisionApp,
      itbisComision: Number.isFinite(itbis) ? itbis : 0,
      metodoPago: metodo,
      pasajero,
      issueDate: fecha,
    });

    const ncEncf = String(factura.encf ?? "").trim();
    if (!ncEncf) {
      throw new HttpsError("internal", "Pronesoft no devolvió e-NCF de nota de crédito");
    }

    await db()
      .collection("viajes")
      .doc(viajeId)
      .set(
        {
          notaCreditoEncf: ncEncf,
          notaCreditoUrlPdf: factura.documentStampUrl ?? "",
          notaCreditoSecurityCode: factura.securityCode ?? "",
          notaCreditoFecha: fecha,
          notaCreditoMotivo: motivo || "Reembolso administrativo",
          estadoFiscal: "ANULADO_NC",
          fiscalTipoEcfNc: "E34",
          notaCreditoEmitidaEn: FieldValue.serverTimestamp(),
          notaCreditoEmitidaPor: actor,
        },
        { merge: true },
      );

    logger.info("[adminEmitirNotaCreditoViaje]", { viajeId, encfOriginal, ncEncf });

    return {
      ok: true,
      viajeId,
      encfOriginal,
      notaCreditoEncf: ncEncf,
      notaCreditoUrlPdf: factura.documentStampUrl ?? "",
      notaCreditoSecurityCode: factura.securityCode ?? "",
      estadoFiscal: "ANULADO_NC",
    };
  },
);

/** Alias especificado en el plan. */
export const emitirNotaCreditoViaje = adminEmitirNotaCreditoViaje;

function normalizarRncCliente(raw: unknown): string {
  const digits = String(raw ?? "").replace(/\D/g, "");
  if (digits.length < 9 || digits.length > 11) return "";
  return digits;
}

/** Pasajero dueño del viaje: define consumo vs crédito fiscal y dispara emisión. */
export const clienteSolicitarEmisionFiscalViaje = onCall(
  { secrets: pronesoftRuntimeSecrets },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "No autenticado");
    }
    const uid = request.auth.uid;
    const viajeId =
      typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
    const tipo =
      typeof request.data?.tipo === "string"
        ? request.data.tipo.trim().toLowerCase()
        : "consumo";

    if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");
    if (tipo !== "consumo" && tipo !== "credito") {
      throw new HttpsError("invalid-argument", "tipo debe ser consumo o credito");
    }

    const ref = db().collection("viajes").doc(viajeId);
    const snap = await ref.get();
    if (!snap.exists) throw new HttpsError("not-found", "Viaje no encontrado");
    const data = (snap.data() ?? {}) as AnyMap;

    const dueno =
      String(data.uidCliente ?? data.clienteId ?? "").trim();
    if (!dueno || dueno !== uid) {
      throw new HttpsError("permission-denied", "No autorizado");
    }
    if (!viajeEstaCompletado(data)) {
      throw new HttpsError("failed-precondition", "El viaje no está completado");
    }

    const encf = String(data.encf ?? "").trim();
    if (encf) {
      return {
        ok: true,
        yaEmitido: true,
        viajeId,
        encf,
        urlPdf: String(data.urlPdf ?? ""),
      };
    }

    const patch: AnyMap = {
      fiscalV2UltimoIntento: FieldValue.serverTimestamp(),
      fiscalV2EsperandoEleccionCliente: false,
      fiscalV2EsperandoDesde: FieldValue.delete(),
    };

    if (tipo === "credito") {
      const rnc = normalizarRncCliente(request.data?.rnc ?? data.rncFiscal);
      if (!rnc) {
        throw new HttpsError(
          "invalid-argument",
          "RNC inválido (9 a 11 dígitos)",
        );
      }
      patch.rncFiscal = rnc;
      patch.fiscalV2ForzarConsumoE32 = FieldValue.delete();
    } else {
      patch.rncFiscal = FieldValue.delete();
      patch.fiscalV2ForzarConsumoE32 = true;
    }

    if (data.fiscalV2Procesado === true && !encf) {
      patch.fiscalV2Procesado = false;
      patch.fiscalV2Error = false;
      patch.fiscalV2ErrorMensaje = FieldValue.delete();
    }

    await ref.set(patch, { merge: true });

    const fresh = ((await ref.get()).data() ?? {}) as AnyMap;
    const res = await ejecutarEmisionFiscalViajeSiAplica(viajeId, fresh, {
      origen: "manual",
      forzarManual: true,
    });

    const after = ((await ref.get()).data() ?? {}) as AnyMap;

    return {
      ok: res.emitido || String(after.encf ?? "").trim().length > 0,
      emitido: res.emitido,
      yaEmitido: false,
      viajeId,
      encf: String(after.encf ?? ""),
      urlPdf: String(after.urlPdf ?? ""),
      fiscalV2Error: after.fiscalV2Error === true,
      fiscalV2ErrorMensaje: String(after.fiscalV2ErrorMensaje ?? ""),
      fiscalV2Intentos: Number(after.fiscalV2Intentos ?? 0),
    };
  },
);