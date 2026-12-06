import {
  getComisionPorMetodoCached,
  type MetodoComisionViaje,
} from "../comision_viaje_pct.js";
import {
  itbisDesdeComision,
  redondearRd,
} from "../facturacion/calculadora_costos.js";
import type { MetodoPagoFiscal } from "../facturacion/tipos.js";
import { metodoPagoNormalizadoDesde } from "../liquidacion_semanal_viaje.js";

export type ComisionResuelta = {
  comisionApp: number;
  itbisComision: number;
  origen: "viaje" | "config_fallback";
};

export type AnyMap = Record<string, unknown>;

function normEstadoViaje(estado: unknown): string {
  return String(estado ?? "")
    .trim()
    .toLowerCase()
    .replace(/\s+/g, "_");
}

export function viajeEstaCompletado(data: AnyMap | undefined): boolean {
  if (!data) return false;
  if (data.completado === true) return true;
  const e = normEstadoViaje(data.estado);
  return e === "completado" || e === "finalizado";
}

/** Solo la transición a completado (idempotente con reintentos del trigger). */
export function viajeTransicionACompletado(
  before: AnyMap | undefined,
  after: AnyMap | undefined,
): boolean {
  if (!after) return false;
  if (viajeEstaCompletado(before)) return false;
  return viajeEstaCompletado(after);
}

export function viajeYaTieneBilleteraV2(data: AnyMap | undefined): boolean {
  return data?.billeteraV2Aplicada === true;
}

export function viajeFiscalV2Procesado(data: AnyMap | undefined): boolean {
  return data?.fiscalV2Procesado === true;
}

export function taxistaIdDesdeViaje(data: AnyMap): string {
  return String(data.uidTaxista ?? data.taxistaId ?? "").trim();
}

export function tarifaBaseDesdeViaje(data: AnyMap): number | null {
  const precio = data.precio;
  if (typeof precio === "number" && Number.isFinite(precio) && precio >= 0) {
    return Math.round((precio + Number.EPSILON) * 100) / 100;
  }
  const cents = data.precio_cents;
  if (typeof cents === "number" && Number.isFinite(cents) && cents >= 0) {
    return Math.round((cents / 100 + Number.EPSILON) * 100) / 100;
  }
  const tarifaBase = data.tarifaBase;
  if (
    typeof tarifaBase === "number" &&
    Number.isFinite(tarifaBase) &&
    tarifaBase >= 0
  ) {
    return Math.round((tarifaBase + Number.EPSILON) * 100) / 100;
  }
  return null;
}

/** Billetera v2 solo acumula viajes con tarjeta. */
export function esViajeTarjetaParaBilleteraV2(data: AnyMap): boolean {
  return metodoPagoNormalizadoDesde(data) === "tarjeta";
}

export function metodoPagoFiscalDesdeViaje(data: AnyMap): MetodoPagoFiscal | null {
  const norm = metodoPagoNormalizadoDesde(data);
  if (norm === "tarjeta") return "tarjeta";
  if (norm === "efectivo" || norm === "transferencia") return "efectivo";
  return null;
}

export function metodoComisionDesdeViaje(data: AnyMap): MetodoComisionViaje {
  const norm = metodoPagoNormalizadoDesde(data);
  if (norm === "transferencia") return "transferencia";
  if (norm === "efectivo") return "efectivo";
  return "tarjeta";
}

/** Lee comisión cerrada en RD$ sin fallback. */
export function comisionAppDesdeCamposViaje(data: AnyMap): number | null {
  const cents = data.comision_cents;
  if (typeof cents === "number" && Number.isFinite(cents)) {
    return redondearRd(cents / 100);
  }
  const comision = data.comision;
  if (typeof comision === "number" && Number.isFinite(comision)) {
    return redondearRd(comision);
  }
  if (typeof comision === "string") {
    const n = Number.parseFloat(comision.trim().replace(",", "."));
    if (Number.isFinite(n)) return redondearRd(n);
  }
  return null;
}

/**
 * Fuente de verdad: comisión del viaje; si falta, % en config/comision por método.
 */
export async function resolverComisionAppViaje(
  data: AnyMap,
  tarifaBase: number | null,
): Promise<ComisionResuelta> {
  const desdeViaje = comisionAppDesdeCamposViaje(data);
  if (desdeViaje !== null) {
    const comisionApp = redondearRd(Math.max(0, desdeViaje));
    return {
      comisionApp,
      itbisComision: itbisDesdeComision(comisionApp),
      origen: "viaje",
    };
  }

  if (tarifaBase == null || !Number.isFinite(tarifaBase) || tarifaBase < 0) {
    throw new Error("comision_viaje_sin_datos");
  }

  const metodo = metodoComisionDesdeViaje(data);
  const pct = await getComisionPorMetodoCached(metodo);
  const comisionApp = redondearRd(tarifaBase * (pct / 100));
  return {
    comisionApp,
    itbisComision: itbisDesdeComision(comisionApp),
    origen: "config_fallback",
  };
}
