export type AnyMap = Record<string, unknown>;

export type AgenciaComisionFuente =
  | "transferencia_verificada"
  | "efectivo_confirmado"
  | "tarjeta_capturada";

/** Campos fiscales DGII en `viajes_pool/{poolId}/reservas/{reservaId}` (paridad con viajes). */
export type PoolReservaFiscalV2 = {
  encf?: string;
  urlPdf?: string;
  securityCode?: string;
  fiscalTipoEcf?: string;
  fiscalV2Procesado?: boolean;
  fiscalV2ComisionApp?: number;
  fiscalV2Itbis?: number;
  fiscalV2ComisionOrigen?: string;
  estadoFiscal?: string;
  fiscalV2Error?: boolean;
  fiscalV2ErrorMensaje?: string;
  fiscalV2Intentos?: number;
};

export type EmitirPoolReservaFiscalOpts = {
  origen: "trigger" | "scheduled" | "manual";
  forzarManual?: boolean;
};