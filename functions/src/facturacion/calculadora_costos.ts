import type { MetodoPagoFiscal, ResultadoTarifa } from "./tipos.js";

export const PCT_ITBIS = 0.18;
const PCT_FEE_TARJETA = 0.045;
const FEE_MINIMO_TARJETA = 15;
const PCT_BANCO = 0.035;
const COSTO_PRONESOFT_RD = 2;

export type OpcionesCalculoTarifa = {
  /** Comisión RAI ya cerrada (RD$). */
  comisionApp?: number;
  /** Alternativa: % sobre tarifa base. */
  pctComision?: number;
};

export function redondearRd(valor: number): number {
  return Math.round((valor + Number.EPSILON) * 100) / 100;
}

export function itbisDesdeComision(comisionApp: number): number {
  return redondearRd(Math.max(0, comisionApp) * PCT_ITBIS);
}

function assertTarifa(tarifaBase: number): void {
  if (!Number.isFinite(tarifaBase) || tarifaBase < 0) {
    throw new Error("tarifaBase debe ser un número mayor o igual a 0");
  }
}

function resolverComisionApp(
  base: number,
  opciones?: OpcionesCalculoTarifa,
): number {
  if (
    opciones?.comisionApp !== undefined &&
    Number.isFinite(opciones.comisionApp)
  ) {
    return redondearRd(Math.max(0, opciones.comisionApp));
  }
  if (
    opciones?.pctComision !== undefined &&
    Number.isFinite(opciones.pctComision)
  ) {
    return redondearRd(base * (opciones.pctComision / 100));
  }
  throw new Error(
    "calcularTarifaFinal requiere comisionApp o pctComision en opciones",
  );
}

/**
 * Fee al pasajero solo en tarjeta. Comisión e ITBIS vienen de opciones (monto real o %).
 * El banco se estima sobre el monto capturado (tarifa + fee), que es lo que procesa la tarjeta.
 */
export function calcularTarifaFinal(
  tarifaBase: number,
  metodoPago: MetodoPagoFiscal,
  opciones?: OpcionesCalculoTarifa,
): ResultadoTarifa {
  assertTarifa(tarifaBase);
  const base = redondearRd(tarifaBase);
  const comisionApp = resolverComisionApp(base, opciones);
  const itbisComision = itbisDesdeComision(comisionApp);

  if (metodoPago === "efectivo") {
    return {
      tarifaBase: base,
      metodoPago,
      serviceFee: 0,
      totalPasajero: base,
      comisionApp,
      itbisComision,
      costoBanco: 0,
      costoPronesoft: COSTO_PRONESOFT_RD,
    };
  }

  if (metodoPago !== "tarjeta") {
    throw new Error("metodoPago debe ser efectivo o tarjeta");
  }

  const serviceFee = redondearRd(
    Math.max(FEE_MINIMO_TARJETA, base * PCT_FEE_TARJETA),
  );
  const totalPasajero = redondearRd(base + serviceFee);

  return {
    tarifaBase: base,
    metodoPago,
    serviceFee,
    totalPasajero,
    comisionApp,
    itbisComision,
    costoBanco: redondearRd(totalPasajero * PCT_BANCO),
    costoPronesoft: COSTO_PRONESOFT_RD,
  };
}
