/**
 * Opción B: emisión fiscal tras elección del cliente en el recibo.
 * Auto al completar solo con RNC válido o `fiscalV2AutoEmitir`.
 */
import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";

import type { AnyMap } from "../billetera/viaje_cierre_helpers.js";

const db = () => getFirestore();

/** Tras 24 h sin solicitud del cliente, el scheduler emite E32 por defecto. */
export const FISCAL_ESPERA_CLIENTE_MS = 24 * 60 * 60 * 1000;

export function rncFiscalValidoEnViaje(data: AnyMap): boolean {
  const digits = String(data.rncFiscal ?? "").replace(/\D/g, "");
  return digits.length >= 9 && digits.length <= 11;
}

/** Auto-emitir al completar (E31 si hay RNC en el viaje). */
export function debeEmitirFiscalAutomaticoAlCompletar(data: AnyMap): boolean {
  if (data.fiscalV2AutoEmitir === true) return true;
  return rncFiscalValidoEnViaje(data);
}

function timestampMs(raw: unknown): number {
  if (raw instanceof Timestamp) return raw.toMillis();
  if (raw instanceof Date) return raw.getTime();
  if (typeof raw === "number" && Number.isFinite(raw)) return raw;
  return 0;
}

/** Han pasado ≥ 24 h desde que el viaje quedó esperando elección fiscal. */
export function viajeEsperaClienteVencidaParaE32(
  data: AnyMap,
  ahora = Date.now(),
): boolean {
  if (data.fiscalV2EsperandoEleccionCliente !== true) return false;
  let ms =
    timestampMs(data.fiscalV2EsperandoDesde) ||
    timestampMs(data.completadoEn) ||
    timestampMs(data.finalizadoEn) ||
    timestampMs(data.updatedAt);
  if (ms <= 0) return false;
  return ahora - ms >= FISCAL_ESPERA_CLIENTE_MS;
}

export async function marcarFiscalEsperandoEleccionCliente(
  viajeId: string,
): Promise<void> {
  const id = viajeId.trim();
  if (!id) return;
  await db()
    .collection("viajes")
    .doc(id)
    .set(
      {
        fiscalV2EsperandoEleccionCliente: true,
        fiscalV2EsperandoDesde: FieldValue.serverTimestamp(),
        estadoFiscal: "ESPERA_CLIENTE",
        fiscalV2Procesado: false,
        fiscalV2Error: false,
      },
      { merge: true },
    );
}