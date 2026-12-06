import { calcularTarifaFinal } from "./calculadora_costos.js";
import { emitirEnPronesoft, sinCamposVacios } from "./pronesoft_client.js";
import type {
  CierreFiscalInput,
  CierreFiscalResultado,
  FacturaEmitida,
  MetodoPagoFiscal,
  PasajeroFiscal,
  PronesoftInvoicePayload,
  RegistroFinancieroViaje,
  TaxistaFiscal,
  TipoEcf,
} from "./tipos.js";

const CONCEPTO_COMISION = "Comisión por intermediación de transporte";
const CONCEPTO_RECARGA = "Recarga de saldo por intermediación de transporte";

export function fechaEmisionHoyRd(ahora = new Date()): string {
  const fmt = new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Santo_Domingo",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  });
  return fmt.format(ahora);
}

function rncLimpio(rnc: string | undefined): string {
  return (rnc ?? "").replace(/\s+/g, "").trim();
}

function metodoPagoCode(metodo: MetodoPagoFiscal): "1" | "3" {
  return metodo === "tarjeta" ? "3" : "1";
}

export function payloadFacturaServicio(input: {
  invoiceType: "31" | "32" | "34";
  issueDate: string;
  metodoPago: MetodoPagoFiscal;
  concepto: string;
  montoBase: number;
  itbis: number;
  buyer?: { taxId: string; name: string };
  modifiedInvoiceNumber?: string;
  creditNoteReason?: string;
}): PronesoftInvoicePayload {
  const total = Math.round((input.montoBase + input.itbis) * 100) / 100;
  const payload: PronesoftInvoicePayload = {
    invoiceType: input.invoiceType,
    issueDate: input.issueDate,
    paymentForms: [
      {
        method: metodoPagoCode(input.metodoPago),
        amount: total,
      },
    ],
    items: [
      {
        name: input.concepto,
        type: "2",
        billingIndicator: "1",
        quantity: 1,
        unitPrice: input.montoBase,
        amount: input.montoBase,
      },
    ],
  };
  if (input.invoiceType === "31" && input.buyer) {
    payload.buyer = input.buyer;
  }
  if (input.invoiceType === "34") {
    if (input.modifiedInvoiceNumber?.trim()) {
      payload.modifiedInvoiceNumber = input.modifiedInvoiceNumber.trim();
    }
    if (input.creditNoteReason?.trim()) {
      payload.creditNoteReason = input.creditNoteReason.trim();
    }
    if (input.buyer) payload.buyer = input.buyer;
  }
  return sinCamposVacios(payload as unknown as Record<string, unknown>) as unknown as PronesoftInvoicePayload;
}

export function payloadFacturaCliente(input: {
  pasajero: PasajeroFiscal;
  comisionApp: number;
  itbisComision: number;
  metodoPago: MetodoPagoFiscal;
  issueDate: string;
}): PronesoftInvoicePayload {
  const rnc = rncLimpio(input.pasajero.rnc);
  const nombre = input.pasajero.nombre.trim();
  if (rnc) {
    if (!nombre) throw new Error("E31 del pasajero requiere nombre");
    return payloadFacturaServicio({
      invoiceType: "31",
      issueDate: input.issueDate,
      metodoPago: input.metodoPago,
      concepto: CONCEPTO_COMISION,
      montoBase: input.comisionApp,
      itbis: input.itbisComision,
      buyer: { taxId: rnc, name: nombre },
    });
  }
  return payloadFacturaServicio({
    invoiceType: "32",
    issueDate: input.issueDate,
    metodoPago: input.metodoPago,
    concepto: CONCEPTO_COMISION,
    montoBase: input.comisionApp,
    itbis: input.itbisComision,
  });
}

export function payloadFacturaTaxista(input: {
  taxista: TaxistaFiscal;
  montoRecarga: number;
  itbis: number;
  issueDate: string;
  metodoPago?: MetodoPagoFiscal;
}): PronesoftInvoicePayload {
  const rnc = rncLimpio(input.taxista.rnc);
  const nombre = input.taxista.nombre.trim();
  if (rnc && !nombre) throw new Error("E31 del taxista requiere nombre");
  return payloadFacturaServicio({
    invoiceType: rnc ? "31" : "32",
    issueDate: input.issueDate,
    metodoPago: input.metodoPago ?? "tarjeta",
    concepto: CONCEPTO_RECARGA,
    montoBase: input.montoRecarga,
    itbis: input.itbis,
    buyer: rnc ? { taxId: rnc, name: nombre } : undefined,
  });
}

function facturaDesdeRespuesta(input: {
  tipo: TipoEcf;
  montoComision: number;
  itbis: number;
  fecha: string;
  encf: string;
  estadoDGII: string;
  documentStampUrl: string;
  securityCode: string;
  xmlContent: string;
}): FacturaEmitida {
  const totalFactura = Math.round((input.montoComision + input.itbis) * 100) / 100;
  return {
    encf: input.encf,
    tipo: input.tipo,
    montoComision: input.montoComision,
    itbis: input.itbis,
    totalFactura,
    fecha: input.fecha,
    estadoDGII: input.estadoDGII,
    documentStampUrl: input.documentStampUrl,
    securityCode: input.securityCode,
    xmlContent: input.xmlContent,
  };
}

export async function emitirFacturaCliente(input: {
  pasajero: PasajeroFiscal;
  comisionApp: number;
  itbisComision: number;
  metodoPago: MetodoPagoFiscal;
  issueDate?: string;
}): Promise<FacturaEmitida> {
  const fecha = input.issueDate ?? fechaEmisionHoyRd();
  const payload = payloadFacturaCliente({ ...input, issueDate: fecha });
  const respuesta = await emitirEnPronesoft(payload);
  return facturaDesdeRespuesta({
    tipo: payload.invoiceType === "31" ? "E31" : "E32",
    montoComision: input.comisionApp,
    itbis: input.itbisComision,
    fecha,
    ...respuesta,
  });
}

export async function emitirFacturaTaxista(
  taxista: TaxistaFiscal,
  montoRecarga: number,
  opciones?: { metodoPago?: MetodoPagoFiscal; issueDate?: string },
): Promise<FacturaEmitida> {
  if (!Number.isFinite(montoRecarga) || montoRecarga < 0) {
    throw new Error("montoRecarga debe ser un número mayor o igual a 0");
  }
  const itbis = Math.round(montoRecarga * 0.18 * 100) / 100;
  const fecha = opciones?.issueDate ?? fechaEmisionHoyRd();
  const payload = payloadFacturaTaxista({
    taxista,
    montoRecarga,
    itbis,
    issueDate: fecha,
    metodoPago: opciones?.metodoPago,
  });
  const respuesta = await emitirEnPronesoft(payload);
  return facturaDesdeRespuesta({
    tipo: payload.invoiceType === "31" ? "E31" : "E32",
    montoComision: montoRecarga,
    itbis,
    fecha,
    ...respuesta,
  });
}

export function registroDesdeCalculo(
  viajeId: string,
  calculo: ReturnType<typeof calcularTarifaFinal>,
): RegistroFinancieroViaje {
  const id = viajeId.trim();
  if (!id) throw new Error("viajeId es obligatorio");
  return {
    viajeId: id,
    tarifaBase: calculo.tarifaBase,
    serviceFee: calculo.serviceFee,
    comisionApp: calculo.comisionApp,
    itbisComision: calculo.itbisComision,
    metodoPago: calculo.metodoPago,
    costoBanco: calculo.costoBanco,
    costoPronesoft: calculo.costoPronesoft,
  };
}

/**
 * Se llama después de que el pago del viaje ya quedó confirmado.
 * No cobra, no navega y no altera el viaje: calcula el margen y emite el e-CF de la comisión.
 */
export async function procesarFiscalTrasPagoConfirmado(
  input: CierreFiscalInput,
): Promise<CierreFiscalResultado> {
  const opciones =
    input.comisionApp !== undefined && Number.isFinite(input.comisionApp)
      ? { comisionApp: input.comisionApp }
      : input.pctComision !== undefined && Number.isFinite(input.pctComision)
        ? { pctComision: input.pctComision }
        : undefined;

  if (!opciones) {
    throw new Error(
      "procesarFiscalTrasPagoConfirmado requiere comisionApp o pctComision",
    );
  }

  const calculo = calcularTarifaFinal(
    input.tarifaBase,
    input.metodoPago,
    opciones,
  );

  const comisionFactura = calculo.comisionApp;
  const itbisFactura =
    input.itbisComision !== undefined && Number.isFinite(input.itbisComision)
      ? Math.round((input.itbisComision + Number.EPSILON) * 100) / 100
      : calculo.itbisComision;

  const registro: RegistroFinancieroViaje = {
    ...registroDesdeCalculo(input.viajeId, calculo),
    comisionApp: comisionFactura,
    itbisComision: itbisFactura,
  };

  const factura = await emitirFacturaCliente({
    pasajero: input.pasajero,
    comisionApp: comisionFactura,
    itbisComision: itbisFactura,
    metodoPago: input.metodoPago,
    issueDate: input.issueDate,
  });
  return { registro, factura };
}

/** Mismo cierre, con el nombre del plan original. */
export const registrarCierreFiscalTrasPago = procesarFiscalTrasPagoConfirmado;

/** Nota de crédito E34 referenciando e-NCF de comisión ya emitido. */
export async function emitirNotaCreditoFiscalViaje(input: {
  encfOriginal: string;
  motivo: string;
  comisionApp: number;
  itbisComision: number;
  metodoPago: MetodoPagoFiscal;
  pasajero?: PasajeroFiscal;
  issueDate?: string;
}): Promise<FacturaEmitida> {
  const encfMod = input.encfOriginal.trim();
  if (!encfMod) throw new Error("e-NCF original requerido para E34");
  const motivo = input.motivo.trim() || "Reembolso / anulación comisión RAI";
  const fecha = input.issueDate ?? fechaEmisionHoyRd();
  const rnc = rncLimpio(input.pasajero?.rnc);
  const nombre = input.pasajero?.nombre?.trim() ?? "";
  const payload = payloadFacturaServicio({
    invoiceType: "34",
    issueDate: fecha,
    metodoPago: input.metodoPago,
    concepto: `Nota de crédito: ${CONCEPTO_COMISION}`,
    montoBase: input.comisionApp,
    itbis: input.itbisComision,
    modifiedInvoiceNumber: encfMod,
    creditNoteReason: motivo,
    buyer: rnc && nombre ? { taxId: rnc, name: nombre } : undefined,
  });
  const respuesta = await emitirEnPronesoft(payload);
  return facturaDesdeRespuesta({
    tipo: "E34",
    montoComision: input.comisionApp,
    itbis: input.itbisComision,
    fecha,
    ...respuesta,
  });
}
