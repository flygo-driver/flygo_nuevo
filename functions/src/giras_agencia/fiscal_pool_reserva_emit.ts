/**
 * e-CF DGII/Pronesoft por reserva de gira (solo comisión RAI + ITBIS).
 * No altera cobros ni comisión de pool_finance; timbra post `estado: pagado`.
 */
import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions";

import {
  fechaEmisionHoyRd,
  procesarFiscalTrasPagoConfirmado,
} from "../facturacion/facturacion_service.js";
import { itbisDesdeComision } from "../facturacion/calculadora_costos.js";
import type { MetodoPagoFiscal, PasajeroFiscal } from "../facturacion/tipos.js";
import type { AnyMap, EmitirPoolReservaFiscalOpts } from "./types.js";

const db = () => getFirestore();

export const FISCAL_GIRA_RESERVA_MAX_INTENTOS = 5;
export const FISCAL_GIRA_RESERVA_VENTANA_MS = 72 * 60 * 60 * 1000;
const FISCAL_V2_ERROR_MSG_MAX = 500;

function round2(n: number): number {
  return Math.round(n * 100) / 100;
}

function numOr0(v: unknown): number {
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string") {
    const n = Number(v);
    if (Number.isFinite(n)) return n;
  }
  return 0;
}

function mensajeErrorFiscalPronesoft(error: unknown): string {
  let raw = String(error ?? "Error desconocido").trim();
  if (/<html/i.test(raw) || /<!doctype/i.test(raw)) {
    const titulo = raw.match(/<title[^>]*>([^<]+)/i)?.[1]?.trim();
    raw = titulo
      ? `Pronesoft OAuth: URL base incorrecta (página «${titulo}»).`
      : "Pronesoft OAuth: URL base incorrecta (HTML en lugar de API).";
  }
  if (raw.length <= FISCAL_V2_ERROR_MSG_MAX) return raw;
  return `${raw.slice(0, FISCAL_V2_ERROR_MSG_MAX - 1)}…`;
}

function numeroIntentos(data: AnyMap): number {
  const n = Number(data.fiscalV2Intentos ?? 0);
  return Number.isFinite(n) && n >= 0 ? Math.floor(n) : 0;
}

function reservaDentroVentanaReintento(data: AnyMap, ahora = Date.now()): boolean {
  const ts =
    data.fiscalV2ErrorEn ??
    data.fiscalV2UltimoIntento ??
    data.fiscalV2ProcesadoEn ??
    data.pagadoAt ??
    data.updatedAt;
  let ms = 0;
  if (ts instanceof Timestamp) ms = ts.toMillis();
  else if (ts instanceof Date) ms = ts.getTime();
  else if (typeof ts === "number" && Number.isFinite(ts)) ms = ts;
  if (ms <= 0) return true;
  return ahora - ms <= FISCAL_GIRA_RESERVA_VENTANA_MS;
}

export function reservaEstaPagada(data: AnyMap | undefined): boolean {
  if (!data) return false;
  return String(data.estado ?? "").trim().toLowerCase() === "pagado";
}

function tipoEcfDesdeEncf(encf: string): "E31" | "E32" | "E34" | "" {
  const u = encf.toUpperCase();
  if (u.includes("E31")) return "E31";
  if (u.includes("E32")) return "E32";
  if (u.includes("E34")) return "E34";
  return "";
}

export function metodoPagoFiscalDesdeReserva(reserva: AnyMap): MetodoPagoFiscal | null {
  const m = String(reserva.metodoPago ?? "").trim().toLowerCase();
  if (m === "tarjeta") return "tarjeta";
  if (m === "transferencia" || m === "efectivo") return "efectivo";
  return null;
}

export async function pasajeroFiscalDesdeReserva(
  reserva: AnyMap,
): Promise<PasajeroFiscal> {
  const rncReserva = String(reserva.rncFiscal ?? "").trim();
  const forzarE32Doc = reserva.fiscalV2ForzarConsumoE32 === true;
  const uidCliente = String(reserva.uidCliente ?? "").trim();
  if (!uidCliente) {
    return {
      nombre: "Pasajero RAI",
      ...(rncReserva && !forzarE32Doc ? { rnc: rncReserva } : {}),
    };
  }
  try {
    const snap = await db().collection("usuarios").doc(uidCliente).get();
    const u = snap.data() as AnyMap | undefined;
    if (!u) {
      return {
        nombre: "Pasajero RAI",
        ...(rncReserva && !forzarE32Doc ? { rnc: rncReserva } : {}),
      };
    }
    const nombre = String(u.nombre ?? u.displayName ?? u.nombreCompleto ?? "").trim();
    const rncUsuario = String(u.rnc ?? u.RNC ?? "").trim();
    const forzarE32 = reserva.fiscalV2ForzarConsumoE32 === true;
    const rnc = forzarE32 ? "" : rncReserva || rncUsuario;
    return {
      nombre: nombre || "Pasajero RAI",
      ...(rnc ? { rnc } : {}),
    };
  } catch (e) {
    logger.warn("[fiscal_pool_reserva] pasajero lookup", { error: String(e) });
    return {
      nombre: "Pasajero RAI",
      ...(rncReserva && !forzarE32Doc ? { rnc: rncReserva } : {}),
    };
  }
}

/** Fuente fiscal: `comisionRaiRd` en reserva; fallback % del pool al publicar. */
export function resolverComisionItbisReserva(
  reserva: AnyMap,
  pool: AnyMap,
): { comisionApp: number; itbisComision: number; origen: "reserva" | "pool_pct" } {
  let comisionApp = round2(Math.max(0, numOr0(reserva.comisionRaiRd)));
  let origen: "reserva" | "pool_pct" = "reserva";
  if (comisionApp <= 1e-9) {
    const total = round2(Math.max(0, numOr0(reserva.total)));
    const pct = numOr0(pool.comisionGiraPctUsado);
    if (total > 0 && pct > 1e-6) {
      comisionApp = round2(total * (pct / 100));
      origen = "pool_pct";
    }
  }
  const itbisComision = itbisDesdeComision(comisionApp);
  return { comisionApp, itbisComision, origen };
}

function reservaRef(poolId: string, reservaId: string) {
  return db()
    .collection("viajes_pool")
    .doc(poolId.trim())
    .collection("reservas")
    .doc(reservaId.trim());
}

function fiscalDocumentoId(poolId: string, reservaId: string): string {
  return `pool_${poolId.trim()}_${reservaId.trim()}`;
}

export async function ejecutarEmisionFiscalPoolReservaSiAplica(
  poolId: string,
  reservaId: string,
  opts: EmitirPoolReservaFiscalOpts,
): Promise<{ emitido: boolean }> {
  const pid = poolId.trim();
  const rid = reservaId.trim();
  if (!pid || !rid) return { emitido: false };

  const ref = reservaRef(pid, rid);
  const snap = await ref.get();
  if (!snap.exists) return { emitido: false };
  let data = (snap.data() ?? {}) as AnyMap;

  if (!reservaEstaPagada(data)) return { emitido: false };

  const encfDoc = String(data.encf ?? "").trim();
  if (encfDoc) {
    await ref.set(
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

  if (data.fiscalV2Procesado === true && !opts.forzarManual) {
    return { emitido: false };
  }

  const intentos = numeroIntentos(data);
  if (intentos >= FISCAL_GIRA_RESERVA_MAX_INTENTOS && !opts.forzarManual) {
    logger.warn("[fiscal_pool_reserva] max intentos", { poolId: pid, reservaId: rid, intentos });
    return { emitido: false };
  }

  if (!opts.forzarManual && data.fiscalV2Error !== true) {
    if (opts.origen === "scheduled") return { emitido: false };
  }

  if (!opts.forzarManual && !reservaDentroVentanaReintento(data)) {
    return { emitido: false };
  }

  const metodoFiscal = metodoPagoFiscalDesdeReserva(data);
  if (!metodoFiscal) {
    logger.warn("[fiscal_pool_reserva] método fiscal no mapeable", { poolId: pid, reservaId: rid });
    return { emitido: false };
  }

  const poolSnap = await db().collection("viajes_pool").doc(pid).get();
  const pool = (poolSnap.data() ?? {}) as AnyMap;

  const freshSnap = await ref.get();
  data = (freshSnap.data() ?? {}) as AnyMap;
  const encfFresh = String(data.encf ?? "").trim();
  if (encfFresh) return { emitido: false };

  const tarifaBase = round2(Math.max(0, numOr0(data.total)));
  const { comisionApp, itbisComision, origen } = resolverComisionItbisReserva(data, pool);
  if (comisionApp <= 1e-9) {
    logger.warn("[fiscal_pool_reserva] comisión cero, omitir", { poolId: pid, reservaId: rid });
    return { emitido: false };
  }

  const intentosFresh = numeroIntentos(data);
  const fiscalPatch: AnyMap = {
    fiscalV2ComisionApp: comisionApp,
    fiscalV2Itbis: itbisComision,
    fiscalV2ComisionOrigen: origen,
  };

  try {
    const pasajero = await pasajeroFiscalDesdeReserva(data);
    const fiscalResult = await procesarFiscalTrasPagoConfirmado({
      viajeId: fiscalDocumentoId(pid, rid),
      tarifaBase,
      metodoPago: metodoFiscal,
      pasajero,
      issueDate: fechaEmisionHoyRd(),
      comisionApp,
      itbisComision,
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
      await ref.set(fiscalPatch, { merge: true });
      logger.info("[fiscal_pool_reserva] e-CF emitido", {
        poolId: pid,
        reservaId: rid,
        origen: opts.origen,
        encf,
        tipo,
        comisionApp,
        itbisComision,
      });
      return { emitido: true };
    }

    fiscalPatch.fiscalV2Procesado = false;
    fiscalPatch.fiscalV2Error = true;
    fiscalPatch.fiscalV2ErrorMensaje = "Pronesoft respondió sin e-NCF válido";
    fiscalPatch.fiscalV2ErrorEn = FieldValue.serverTimestamp();
    fiscalPatch.fiscalV2Intentos = intentosFresh + 1;
    fiscalPatch.fiscalV2UltimoIntento = FieldValue.serverTimestamp();
    fiscalPatch.estadoFiscal = "ERROR";
    await ref.set(fiscalPatch, { merge: true });
    return { emitido: false };
  } catch (fiscalErr) {
    logger.error("[fiscal_pool_reserva] Pronesoft/DGII", {
      poolId: pid,
      reservaId: rid,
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
    return { emitido: false };
  }
}

export type PoolReservaFiscalKey = { poolId: string; reservaId: string };

export async function listarReservasGiraFiscalesPendientesReintento(
  limite = 40,
): Promise<PoolReservaFiscalKey[]> {
  const snap = await db()
    .collectionGroup("reservas")
    .where("fiscalV2Error", "==", true)
    .where("fiscalV2Procesado", "==", false)
    .limit(limite)
    .get();

  const out: PoolReservaFiscalKey[] = [];
  const ahora = Date.now();
  for (const doc of snap.docs) {
    const data = (doc.data() ?? {}) as AnyMap;
    if (!reservaEstaPagada(data)) continue;
    if (String(data.encf ?? "").trim()) continue;
    if (numeroIntentos(data) >= FISCAL_GIRA_RESERVA_MAX_INTENTOS) continue;
    if (!reservaDentroVentanaReintento(data, ahora)) continue;
    const path = doc.ref.path.split("/");
    const poolIdx = path.indexOf("viajes_pool");
    if (poolIdx < 0 || path.length < poolIdx + 4) continue;
    const poolId = path[poolIdx + 1] ?? "";
    const reservaId = doc.id;
    if (!poolId || !reservaId) continue;
    out.push({ poolId, reservaId });
  }
  return out;
}