/**
 * Emisión fiscal idempotente + metadatos de reintento (72 h DGII).
 * No altera tarifas ni viaje en curso; solo timbrado Pronesoft post-completado.
 */
import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions";

import {
  fechaEmisionHoyRd,
  procesarFiscalTrasPagoConfirmado,
} from "./facturacion_service.js";
import type { PasajeroFiscal } from "./tipos.js";
import {
  metodoPagoFiscalDesdeViaje,
  resolverComisionAppViaje,
  tarifaBaseDesdeViaje,
  viajeEstaCompletado,
  viajeFiscalV2Procesado,
  type AnyMap,
  type ComisionResuelta,
} from "../billetera/viaje_cierre_helpers.js";
import { viajeEsperaClienteVencidaParaE32 } from "./fiscal_espera_cliente.js";

const db = () => getFirestore();

export const FISCAL_V2_MAX_INTENTOS = 5;
export const FISCAL_V2_VENTANA_MS = 72 * 60 * 60 * 1000;
const FISCAL_V2_ERROR_MSG_MAX = 500;

export type FiscalEmitOrigen =
  | "trigger"
  | "scheduled"
  | "scheduled_e32_vencimiento"
  | "manual";

function mensajeErrorFiscalPronesoft(error: unknown): string {
  let raw = String(error ?? "Error desconocido").trim();
  if (/<html/i.test(raw) || /<!doctype/i.test(raw)) {
    const titulo = raw.match(/<title[^>]*>([^<]+)/i)?.[1]?.trim();
    raw = titulo
      ? `Pronesoft OAuth: URL base incorrecta (página «${titulo}»). Corrija PRONESOFT_API_BASE con la URL que indique Pronesoft (no un sitio genérico).`
      : "Pronesoft OAuth: URL base incorrecta (HTML en lugar de API). Revise PRONESOFT_API_BASE.";
  }
  if (raw.length <= FISCAL_V2_ERROR_MSG_MAX) return raw;
  return `${raw.slice(0, FISCAL_V2_ERROR_MSG_MAX - 1)}…`;
}

function numeroIntentos(data: AnyMap): number {
  const n = Number(data.fiscalV2Intentos ?? 0);
  return Number.isFinite(n) && n >= 0 ? Math.floor(n) : 0;
}

function viajeDentroVentanaReintento(data: AnyMap, ahora = Date.now()): boolean {
  const ts =
    data.fiscalV2ErrorEn ??
    data.fiscalV2UltimoIntento ??
    data.fiscalV2ProcesadoEn ??
    data.finalizadoEn ??
    data.completadoEn ??
    data.updatedAt;
  let ms = 0;
  if (ts instanceof Timestamp) ms = ts.toMillis();
  else if (ts instanceof Date) ms = ts.getTime();
  else if (typeof ts === "number" && Number.isFinite(ts)) ms = ts;
  if (ms <= 0) return true;
  return ahora - ms <= FISCAL_V2_VENTANA_MS;
}

export async function pasajeroFiscalDesdeViaje(
  viajeId: string,
  data: AnyMap,
): Promise<PasajeroFiscal> {
  const rncViaje = String(data.rncFiscal ?? "").trim();
  const uidCliente = String(data.uidCliente ?? data.clienteId ?? "").trim();
  const forzarE32Doc = data.fiscalV2ForzarConsumoE32 === true;
  if (!uidCliente) {
    return {
      nombre: "Pasajero RAI",
      ...(rncViaje && !forzarE32Doc ? { rnc: rncViaje } : {}),
    };
  }
  try {
    const snap = await db().collection("usuarios").doc(uidCliente).get();
    const u = snap.data() as AnyMap | undefined;
    if (!u) {
      return {
        nombre: "Pasajero RAI",
        ...(rncViaje && !forzarE32Doc ? { rnc: rncViaje } : {}),
      };
    }
    const nombre = String(
      u.nombre ?? u.displayName ?? u.nombreCompleto ?? "",
    ).trim();
    const rncUsuario = String(u.rnc ?? u.RNC ?? "").trim();
    const forzarE32 = data.fiscalV2ForzarConsumoE32 === true;
    const rnc = forzarE32 ? "" : rncViaje || rncUsuario;
    return {
      nombre: nombre || "Pasajero RAI",
      ...(rnc ? { rnc } : {}),
    };
  } catch (e) {
    logger.warn("[fiscal_viaje_emit] pasajero lookup", {
      viajeId,
      error: String(e),
    });
    return {
      nombre: "Pasajero RAI",
      ...(rncViaje && !forzarE32Doc ? { rnc: rncViaje } : {}),
    };
  }
}

function tipoEcfDesdeEncf(encf: string): "E31" | "E32" | "E34" | "" {
  const u = encf.toUpperCase();
  if (u.includes("E31")) return "E31";
  if (u.includes("E32")) return "E32";
  if (u.includes("E34")) return "E34";
  return "";
}

/**
 * Emite e-CF si el viaje está completado, sin encf y no superó reintentos.
 * Retorna comisión resuelta (útil para billetera tarjeta en el mismo trigger).
 */
export async function ejecutarEmisionFiscalViajeSiAplica(
  viajeId: string,
  data: AnyMap,
  opts: { origen: FiscalEmitOrigen; forzarManual?: boolean },
): Promise<{ comisionCierre?: ComisionResuelta; emitido: boolean }> {
  const id = viajeId.trim();
  if (!id) return { emitido: false };

  if (!viajeEstaCompletado(data)) return { emitido: false };

  const encfDoc = String(data.encf ?? "").trim();
  if (encfDoc) {
    await db()
      .collection("viajes")
      .doc(id)
      .set(
        {
          fiscalV2Procesado: true,
          fiscalV2Error: false,
          fiscalV2ErrorMensaje: FieldValue.delete(),
          fiscalV2ErrorEn: FieldValue.delete(),
          estadoFiscal: data.estadoFiscal ?? "EMITIDO",
        },
        { merge: true },
      );
    return { emitido: false };
  }

  if (viajeFiscalV2Procesado(data) && !opts.forzarManual) {
    return { emitido: false };
  }

  const intentos = numeroIntentos(data);
  if (intentos >= FISCAL_V2_MAX_INTENTOS && !opts.forzarManual) {
    logger.warn("[fiscal_viaje_emit] max intentos", { viajeId: id, intentos });
    return { emitido: false };
  }

  if (!opts.forzarManual && data.fiscalV2Error !== true) {
    if (opts.origen === "scheduled") return { emitido: false };
  }

  if (opts.origen === "scheduled_e32_vencimiento") {
    if (data.fiscalV2EsperandoEleccionCliente !== true) {
      return { emitido: false };
    }
    if (!viajeEsperaClienteVencidaParaE32(data)) {
      return { emitido: false };
    }
  }

  if (!opts.forzarManual && !viajeDentroVentanaReintento(data)) {
    return { emitido: false };
  }

  const metodoFiscal = metodoPagoFiscalDesdeViaje(data);
  if (!metodoFiscal) {
    logger.warn("[fiscal_viaje_emit] método fiscal no mapeable", { viajeId: id });
    return { emitido: false };
  }

  const ref = db().collection("viajes").doc(id);
  const freshSnap = await ref.get();
  let fresh = (freshSnap.data() ?? {}) as AnyMap;
  const encfFresh = String(fresh.encf ?? "").trim();
  if (encfFresh) {
    return { emitido: false };
  }

  if (opts.origen === "scheduled_e32_vencimiento") {
    await ref.set(
      {
        rncFiscal: FieldValue.delete(),
        fiscalV2AutoE32Desde: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    const reSnap = await ref.get();
    if (reSnap.exists) {
      fresh = (reSnap.data() ?? {}) as AnyMap;
    } else {
      delete fresh.rncFiscal;
    }
  }

  const tarifaBase = tarifaBaseDesdeViaje(fresh) ?? tarifaBaseDesdeViaje(data) ?? 0;
  let comisionCierre: ComisionResuelta | undefined;
  try {
    comisionCierre = await resolverComisionAppViaje(fresh, tarifaBase);
  } catch (comisionErr) {
    logger.error("[fiscal_viaje_emit] comisión pre-fiscal", {
      viajeId: id,
      error: String(comisionErr),
    });
    return { emitido: false, comisionCierre };
  }

  const intentosFresh = numeroIntentos(fresh);
  const fiscalPatch: AnyMap = {
    fiscalV2ComisionApp: comisionCierre.comisionApp,
    fiscalV2Itbis: comisionCierre.itbisComision,
    fiscalV2ComisionOrigen: comisionCierre.origen,
  };

  try {
    const pasajero = await pasajeroFiscalDesdeViaje(id, fresh);
    const fiscalResult = await procesarFiscalTrasPagoConfirmado({
      viajeId: id,
      tarifaBase,
      metodoPago: metodoFiscal,
      pasajero,
      issueDate: fechaEmisionHoyRd(),
      comisionApp: comisionCierre.comisionApp,
      itbisComision: comisionCierre.itbisComision,
    });
    const factura = fiscalResult.factura;
    const encf = String(factura?.encf ?? "").trim();
    const urlPdf = String(factura?.documentStampUrl ?? "").trim();
    const securityCode = String(factura?.securityCode ?? "").trim();
    const tipo = factura?.tipo ?? tipoEcfDesdeEncf(encf);

    if (encf) {
      fiscalPatch.encf = encf;
      if (urlPdf) fiscalPatch.urlPdf = urlPdf;
      if (securityCode) fiscalPatch.securityCode = securityCode;
      if (tipo) fiscalPatch.fiscalTipoEcf = tipo;
      fiscalPatch.fiscalV2Procesado = true;
      fiscalPatch.fiscalV2ProcesadoEn = FieldValue.serverTimestamp();
      fiscalPatch.fiscalV2Error = false;
      fiscalPatch.fiscalV2ErrorMensaje = FieldValue.delete();
      fiscalPatch.fiscalV2ErrorEn = FieldValue.delete();
      fiscalPatch.estadoFiscal = "EMITIDO";
      fiscalPatch.fiscalV2EsperandoEleccionCliente = false;
      fiscalPatch.fiscalV2EsperandoDesde = FieldValue.delete();
      fiscalPatch.fiscalV2ForzarConsumoE32 = FieldValue.delete();
      await ref.set(fiscalPatch, { merge: true });
      logger.info("[fiscal_viaje_emit] e-CF emitido", {
        viajeId: id,
        origen: opts.origen,
        encf,
        tipo,
      });
      return { comisionCierre, emitido: true };
    }

    fiscalPatch.fiscalV2Procesado = false;
    fiscalPatch.fiscalV2Error = true;
    fiscalPatch.fiscalV2ErrorMensaje = "Pronesoft respondió sin e-NCF válido";
    fiscalPatch.fiscalV2ErrorEn = FieldValue.serverTimestamp();
    fiscalPatch.fiscalV2Intentos = intentosFresh + 1;
    fiscalPatch.fiscalV2UltimoIntento = FieldValue.serverTimestamp();
    fiscalPatch.estadoFiscal = "ERROR";
    await ref.set(fiscalPatch, { merge: true });
    return { comisionCierre, emitido: false };
  } catch (fiscalErr) {
    logger.error("[fiscal_viaje_emit] Pronesoft/DGII", {
      viajeId: id,
      origen: opts.origen,
      error: String(fiscalErr),
    });
    fiscalPatch.fiscalV2Procesado = false;
    fiscalPatch.fiscalV2Error = true;
    fiscalPatch.fiscalV2ErrorMensaje = mensajeErrorFiscalPronesoft(fiscalErr);
    fiscalPatch.fiscalV2ErrorEn = FieldValue.serverTimestamp();
    fiscalPatch.fiscalV2Intentos = intentosFresh + 1;
    fiscalPatch.fiscalV2UltimoIntento = FieldValue.serverTimestamp();
    fiscalPatch.estadoFiscal = "ERROR";
    await ref.set(fiscalPatch, { merge: true });
    return { comisionCierre, emitido: false };
  }
}

export async function listarViajesFiscalesPendientesReintento(
  limite = 40,
): Promise<string[]> {
  const snap = await db()
    .collection("viajes")
    .where("fiscalV2Error", "==", true)
    .where("fiscalV2Procesado", "==", false)
    .limit(limite)
    .get();

  const ids: string[] = [];
  const ahora = Date.now();
  for (const doc of snap.docs) {
    const data = (doc.data() ?? {}) as AnyMap;
    if (!viajeEstaCompletado(data)) continue;
    if (String(data.encf ?? "").trim()) continue;
    if (numeroIntentos(data) >= FISCAL_V2_MAX_INTENTOS) continue;
    if (!viajeDentroVentanaReintento(data, ahora)) continue;
    ids.push(doc.id);
  }
  return ids;
}

/** Viajes en espera ≥ 24 h sin e-CF → E32 automático. */
export async function listarViajesFiscalesPendientesAutoE32Vencimiento(
  limite = 40,
): Promise<string[]> {
  const snap = await db()
    .collection("viajes")
    .where("fiscalV2EsperandoEleccionCliente", "==", true)
    .where("completado", "==", true)
    .limit(limite)
    .get();

  const ids: string[] = [];
  const ahora = Date.now();
  for (const doc of snap.docs) {
    const data = (doc.data() ?? {}) as AnyMap;
    if (!viajeEstaCompletado(data)) continue;
    if (String(data.encf ?? "").trim()) continue;
    if (!viajeEsperaClienteVencidaParaE32(data, ahora)) continue;
    if (numeroIntentos(data) >= FISCAL_V2_MAX_INTENTOS) continue;
    if (!viajeDentroVentanaReintento(data, ahora)) continue;
    ids.push(doc.id);
  }
  return ids;
}