/**
 * Lógica pura: confirmación de cobro en efectivo por el taxista (tests + callable).
 */
import { FieldValue } from "firebase-admin/firestore";

import { elegibleLiquidacionSemanalCache, metodoPagoNormalizadoDesde } from "./liquidacion_semanal_viaje.js";

type AnyMap = Record<string, unknown>;

export function uidTaxistaDesdeViaje(d: AnyMap): string {
  return String(d.uidTaxista ?? d.taxistaId ?? "").trim();
}

export function metodoViajeEsEfectivo(d: AnyMap): boolean {
  return String(d.metodoPago ?? "").toLowerCase().includes("efectivo");
}

export function efectivoCobroYaConfirmado(d: AnyMap): boolean {
  const ep = String(d.estadoPago ?? "").trim().toLowerCase();
  return (
    ep === "pagado" ||
    ep === "verificado" ||
    d.pagoEfectivoConfirmadoPorTaxista === true
  );
}

export type ValidacionActorConfirmarCobro =
  | { ok: true }
  | { ok: false; code: "permission-denied" | "unauthenticated"; message: string };

/** Taxista: `uidActor` debe ser exactamente el `uidTaxista` del viaje. */
export function validarActorConfirmarCobroEfectivo(input: {
  uidActor: string;
  role: string;
  viaje: AnyMap;
}): ValidacionActorConfirmarCobro {
  const uidActor = String(input.uidActor ?? "").trim();
  if (!uidActor) {
    return { ok: false, code: "unauthenticated", message: "No autenticado" };
  }
  const role = String(input.role ?? "").trim().toLowerCase();
  if (role !== "taxista" && role !== "admin") {
    return { ok: false, code: "permission-denied", message: "Rol no autorizado" };
  }
  const uidTaxistaDoc = uidTaxistaDesdeViaje(input.viaje);
  if (role === "taxista" && uidTaxistaDoc !== uidActor) {
    return {
      ok: false,
      code: "permission-denied",
      message: "Solo el conductor asignado a este viaje puede confirmar el cobro",
    };
  }
  if (role === "taxista" && !uidTaxistaDoc) {
    return {
      ok: false,
      code: "permission-denied",
      message: "Viaje sin conductor asignado",
    };
  }
  return { ok: true };
}

function toCentsLocal(v: unknown): number {
  if (typeof v === "number" && Number.isFinite(v)) return Math.round(v * 100);
  if (typeof v === "string") {
    const n = Number.parseFloat(v);
    if (Number.isFinite(n)) return Math.round(n * 100);
  }
  return 0;
}

function fromCentsLocal(cents: number): number {
  return Number.parseFloat((cents / 100).toFixed(2));
}

export function montoDeudaClienteRdDesdeViaje(d: AnyMap): number {
  if (typeof d.cobroClienteMontoRd === "number" && Number.isFinite(d.cobroClienteMontoRd)) {
    return Number(d.cobroClienteMontoRd);
  }
  const cents =
    typeof d.precio_cents === "number" && d.precio_cents > 0
      ? Math.trunc(d.precio_cents)
      : toCentsLocal(d.precioFinal ?? d.precio ?? d.total ?? 0);
  return fromCentsLocal(cents);
}

export type PatchConfirmarCobroEfectivo = {
  viajePatch: AnyMap;
  limpiaDeuda: boolean;
  uidCliente: string;
  montoRd: number;
  yaConfirmado: boolean;
};

export function calcularPatchConfirmarCobroEfectivo(
  d: AnyMap,
  role: string,
): PatchConfirmarCobroEfectivo {
  if (efectivoCobroYaConfirmado(d)) {
    return {
      viajePatch: {},
      limpiaDeuda: false,
      uidCliente: "",
      montoRd: 0,
      yaConfirmado: true,
    };
  }

  const now = FieldValue.serverTimestamp();
  const metodoNorm = metodoPagoNormalizadoDesde(d);
  const elegibilidadSemanal = {
    metodoPagoNormalizado: metodoNorm,
    estadoPago: "pagado",
    liquidado: d.liquidado === true,
  };

  const viajePatch: AnyMap = {
    estadoPago: "pagado",
    pagoEfectivoConfirmadoPorTaxista: true,
    pagoEfectivoConfirmadoEn: now,
    pagoEfectivoConfirmadoPor: role === "admin" ? "admin" : "taxista",
    metodoPagoNormalizado: metodoNorm,
    elegibleLiquidacionSemanal: elegibleLiquidacionSemanalCache(elegibilidadSemanal),
    "payment.status": "cash_collected",
    "payment.provider": "cash",
    "payment.updatedAt": now,
    cobroClientePendiente: false,
    pagoATaxistaPendiente: false,
    pagoTaxistaPendiente: false,
    updatedAt: now,
    actualizadoEn: now,
  };

  if (String(d.cobroClienteEstado ?? "").trim().toLowerCase() === "pendiente") {
    viajePatch.cobroClienteEstado = "regularizado";
  }

  const uidCliente = String(d.uidCliente ?? d.clienteId ?? "").trim();
  const limpiaDeuda = uidCliente.length > 0 && d.cobroClientePendiente === true;
  const montoRd = limpiaDeuda ? montoDeudaClienteRdDesdeViaje(d) : 0;

  return {
    viajePatch,
    limpiaDeuda,
    uidCliente,
    montoRd,
    yaConfirmado: false,
  };
}

/** Simula limpieza de deuda en memoria (tests de doble toque). */
export function simularLimpiezaDeudaCliente(
  usuario: AnyMap,
  montoRd: number,
): AnyMap {
  const deudaActual =
    typeof usuario.deudaViajesClienteRd === "number" &&
    Number.isFinite(usuario.deudaViajesClienteRd)
      ? Number(usuario.deudaViajesClienteRd)
      : 0;
  return {
    ...usuario,
    tieneCobroViajePendiente: false,
    deudaViajesClienteRd: Math.max(0, deudaActual - montoRd),
  };
}

/**
 * Aplica confirmación en memoria (para tests idempotencia).
 * Devuelve `{ viaje, usuario, limpioDeuda }` tras cada llamada.
 */
export function aplicarConfirmarCobroEfectivoEnMemoria(input: {
  viaje: AnyMap;
  usuario: AnyMap;
  role: string;
}): { viaje: AnyMap; usuario: AnyMap; limpioDeuda: boolean; yaConfirmado: boolean } {
  const plan = calcularPatchConfirmarCobroEfectivo(input.viaje, input.role);
  if (plan.yaConfirmado) {
    return {
      viaje: input.viaje,
      usuario: input.usuario,
      limpioDeuda: false,
      yaConfirmado: true,
    };
  }
  const viaje: AnyMap = { ...input.viaje, ...plan.viajePatch };
  let usuario = input.usuario;
  let limpioDeuda = false;
  if (plan.limpiaDeuda) {
    usuario = simularLimpiezaDeudaCliente(usuario, plan.montoRd);
    limpioDeuda = true;
  }
  return { viaje, usuario, limpioDeuda, yaConfirmado: false };
}