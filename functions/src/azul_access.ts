/**
 * AZUL E-Commerce: flags globales OFF + usuarios de validación (sandbox Azul).
 * No activa tarjeta para todo el público en Play.
 */
import { getFirestore } from "firebase-admin/firestore";

import { getFinanceConfig } from "./finance.js";

type AnyMap = Record<string, unknown>;

const db = () => getFirestore();

function uidEnLista(raw: unknown, uid: string): boolean {
  if (!Array.isArray(raw)) return false;
  const u = uid.trim();
  return raw.some((x) => String(x ?? "").trim() === u);
}

async function usuarioMarcadoValidacionAzul(uid: string): Promise<boolean> {
  const u = uid.trim();
  if (!u) return false;
  try {
    const snap = await db().collection("usuarios").doc(u).get();
    const d = (snap.data() ?? {}) as AnyMap;
    return d.azulEcommerceValidacion === true;
  } catch {
    return false;
  }
}

export async function azulEcommerceValidacionActiva(): Promise<boolean> {
  const cfg = await getFinanceConfig();
  return cfg.azulEcommerceValidacionActiva === true;
}

/** Cobro tarjeta en viaje (cliente) para [uid]. */
export async function azulPagosViajeHabilitadosParaUid(uid: string): Promise<boolean> {
  const cfg = await getFinanceConfig();
  if (cfg.pagosConTarjetaAzulHabilitados) return true;
  if (cfg.azulEcommerceValidacionActiva !== true) return false;
  const id = uid.trim();
  if (!id) return false;
  if (uidEnLista(cfg.azulEcommerceValidacionUids, id)) return true;
  return usuarioMarcadoValidacionAzul(id);
}

/** Recarga prepago taxista con tarjeta para [uid]. */
export async function azulRecargaHabilitadosParaUid(uid: string): Promise<boolean> {
  const cfg = await getFinanceConfig();
  if (cfg.recargaPrepagoAzulHabilitados) return true;
  if (cfg.azulEcommerceValidacionActiva !== true) return false;
  const id = uid.trim();
  if (!id) return false;
  if (uidEnLista(cfg.azulEcommerceValidacionUids, id)) return true;
  return usuarioMarcadoValidacionAzul(id);
}

/** Retornos AZUL / launch: permitir si hay pagos globales o ventana de validación. */
export async function azulInfraestructuraHabilitada(): Promise<boolean> {
  const cfg = await getFinanceConfig();
  if (
    cfg.pagosConTarjetaAzulHabilitados ||
    cfg.recargaPrepagoAzulHabilitados
  ) {
    return true;
  }
  if (cfg.azulEcommerceValidacionActiva === true) return true;
  const { isPoolPagoTarjetaAzulHabilitado } = await import(
    "./giras_agencia/agencia_comision_config.js"
  );
  return isPoolPagoTarjetaAzulHabilitado();
}