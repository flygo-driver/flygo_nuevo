/** Tipos del módulo fiscal. No dependen de UI, pagos ni navegación. */

export type MetodoPagoFiscal = "efectivo" | "tarjeta";

export type TipoEcf = "E31" | "E32" | "E34";

export type InvoiceTypeCode = "31" | "32" | "34";

export type EstadoFiscalViaje =
  | "EMITIDO"
  | "ANULADO_NC"
  | "PENDIENTE"
  | "ERROR";

export interface FacturaEmitida {
  encf: string;
  tipo: TipoEcf;
  montoComision: number;
  itbis: number;
  totalFactura: number;
  fecha: string;
  estadoDGII: string;
  documentStampUrl: string;
  securityCode: string;
  xmlContent: string;
}

export interface RegistroFinancieroViaje {
  viajeId: string;
  tarifaBase: number;
  serviceFee: number;
  comisionApp: number;
  itbisComision: number;
  metodoPago: MetodoPagoFiscal;
  costoBanco: number;
  costoPronesoft: number;
}

export interface PasajeroFiscal {
  nombre: string;
  rnc?: string;
}

export interface TaxistaFiscal {
  nombre: string;
  rnc?: string;
}

export interface ResultadoTarifa {
  tarifaBase: number;
  metodoPago: MetodoPagoFiscal;
  serviceFee: number;
  totalPasajero: number;
  comisionApp: number;
  itbisComision: number;
  /** 3.5% del monto cobrado con tarjeta (tarifa + fee). En efectivo es 0. */
  costoBanco: number;
  costoPronesoft: number;
}

export interface PronesoftBuyer {
  taxId: string;
  name: string;
}

export interface PronesoftPaymentForm {
  method: "1" | "3";
  amount: number;
}

export interface PronesoftItem {
  name: string;
  /** "2" = servicio. */
  type: "2";
  /** "1" = gravado ITBIS 18%. */
  billingIndicator: "1";
  quantity: number;
  unitPrice: number;
  amount: number;
}

export interface PronesoftInvoicePayload {
  invoiceType: InvoiceTypeCode;
  issueDate: string;
  paymentForms: PronesoftPaymentForm[];
  items: PronesoftItem[];
  buyer?: PronesoftBuyer;
  /** e-NCF modificado (nota de crédito E34). */
  modifiedInvoiceNumber?: string;
  creditNoteReason?: string;
}

export interface CierreFiscalInput {
  viajeId: string;
  tarifaBase: number;
  metodoPago: MetodoPagoFiscal;
  pasajero: PasajeroFiscal;
  /** ISO fecha de emisión. Si falta, se usa hoy en America/Santo_Domingo. */
  issueDate?: string;
  /** Comisión real cerrada en el viaje (prioridad sobre pctComision). */
  comisionApp?: number;
  itbisComision?: number;
  /** Solo si no viene comisionApp (llamadas sin documento de viaje). */
  pctComision?: number;
}

export interface CierreFiscalResultado {
  registro: RegistroFinancieroViaje;
  factura: FacturaEmitida | null;
}
