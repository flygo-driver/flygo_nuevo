import { getFirestore } from "firebase-admin/firestore";

import type { AnyMap } from "./types.js";

const db = () => getFirestore();

const FINANCE_DOC = "finance";
const GIRAS_AGENCIA_DOC = "giras_agencia";

export const GIRAS_AGENCIA_COMISION_PCT_DEFAULT = 15;

const TTL_MS = 60_000;

type ConfigCache = {
  loadedAt: number;
  pagosV2: boolean;
  poolPagoTarjetaAzulHabilitado: boolean;
  comisionPct: number;
  deudaBloqueoPublicacionRd: number;
};

let _cache: ConfigCache | null = null;

function clampPct(v: number): number {
  if (!Number.isFinite(v)) return GIRAS_AGENCIA_COMISION_PCT_DEFAULT;
  return Math.min(100, Math.max(0, v));
}

function numOr(v: unknown, fallback: number): number {
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string") {
    const n = Number(v);
    if (Number.isFinite(n)) return n;
  }
  return fallback;
}

async function loadCached(): Promise<ConfigCache> {
  const now = Date.now();
  if (_cache && now - _cache.loadedAt < TTL_MS) return _cache;

  const [financeSnap, girasSnap] = await Promise.all([
    db().collection("config").doc(FINANCE_DOC).get(),
    db().collection("config").doc(GIRAS_AGENCIA_DOC).get(),
  ]);
  const finance = (financeSnap.data() ?? {}) as AnyMap;
  const giras = (girasSnap.data() ?? {}) as AnyMap;

  _cache = {
    loadedAt: now,
    pagosV2: finance.girasAgenciaPagosV2 === true,
    poolPagoTarjetaAzulHabilitado: giras.poolPagoTarjetaAzulHabilitado === true,
    comisionPct: clampPct(
      numOr(giras.comisionPct, GIRAS_AGENCIA_COMISION_PCT_DEFAULT),
    ),
    deudaBloqueoPublicacionRd: Math.max(
      0,
      numOr(giras.deudaBloqueoPublicacionRd, 0.01),
    ),
  };
  return _cache;
}

/** Flag global: wallet agencia B2B2C (false por defecto en prod). */
export async function isGirasAgenciaPagosV2Enabled(): Promise<boolean> {
  const cfg = await loadCached();
  return cfg.pagosV2;
}

/** Tarjeta AZUL para asientos pool/gira (default false en prod). */
export async function isPoolPagoTarjetaAzulHabilitado(): Promise<boolean> {
  const cfg = await loadCached();
  return cfg.pagosV2 && cfg.poolPagoTarjetaAzulHabilitado;
}

/** % comisión giras desde `config/giras_agencia.comisionPct` (default 15). */
export async function getGirasAgenciaComisionPctCached(): Promise<number> {
  const cfg = await loadCached();
  return cfg.comisionPct;
}

export async function getDeudaBloqueoPublicacionRdCached(): Promise<number> {
  const cfg = await loadCached();
  return cfg.deudaBloqueoPublicacionRd;
}

export function invalidateGirasAgenciaConfigCache(): void {
  _cache = null;
}

export function round2Rd(n: number): number {
  return Number((n + Number.EPSILON).toFixed(2));
}

export function comisionRdDesdeBruto(brutoRd: number, pct: number): number {
  if (!Number.isFinite(brutoRd) || brutoRd <= 0) return 0;
  return round2Rd(brutoRd * (pct / 100));
}