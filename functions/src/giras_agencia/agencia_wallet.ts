import {
  FieldValue,
  getFirestore,
  type DocumentSnapshot,
  type Transaction,
} from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

import {
  comisionRdDesdeBruto,
  getDeudaBloqueoPublicacionRdCached,
  round2Rd,
} from "./agencia_comision_config.js";
import type { AgenciaComisionFuente, AnyMap } from "./types.js";

const db = () => getFirestore();

export function agenciaRef(agenciaId: string) {
  return db().collection("agencias").doc(agenciaId.trim());
}

export function agenciaDocBase(agenciaId: string, agenciaNombre?: string): AnyMap {
  const id = agenciaId.trim();
  return {
    organizadorUid: id,
    agenciaId: id,
    saldoPrepagoComisionRd: 0,
    deudaComisionRd: 0,
    publicacionBloqueada: false,
    ...(agenciaNombre && agenciaNombre.trim() ? { agenciaNombre: agenciaNombre.trim() } : {}),
    creadoEn: FieldValue.serverTimestamp(),
    actualizadoEn: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  };
}

/** Crea doc agencia si no existe (saldo/deuda 0). */
export async function ensureAgenciaDoc(
  agenciaId: string,
  agenciaNombre?: string,
): Promise<void> {
  const id = agenciaId.trim();
  if (!id) return;
  const ref = agenciaRef(id);
  const snap = await ref.get();
  if (snap.exists) return;
  await ref.set(agenciaDocBase(id, agenciaNombre), { merge: true });
}

export function ensureAgenciaDocEnTx(
  tx: Transaction,
  agenciaId: string,
  agenciaNombre?: string,
): void {
  const id = agenciaId.trim();
  if (!id) return;
  const ref = agenciaRef(id);
  tx.set(ref, agenciaDocBase(id, agenciaNombre), { merge: true });
}

export function publicacionBloqueadaPorDeuda(
  deudaRd: number,
  umbralRd: number,
): boolean {
  return deudaRd > umbralRd + 1e-9;
}

/** Lanza si la agencia no puede publicar (deuda o flag). */
export async function assertAgenciaPuedePublicarGira(agenciaId: string): Promise<void> {
  const id = agenciaId.trim();
  if (!id) {
    throw new HttpsError("failed-precondition", "Organizador sin uid de agencia.");
  }
  const snap = await agenciaRef(id).get();
  const data = (snap.data() ?? {}) as AnyMap;
  if (data.publicacionBloqueada === true) {
    throw new HttpsError(
      "failed-precondition",
      "Publicación bloqueada: recargá el saldo prepago de la agencia o pagá la deuda de comisión.",
    );
  }
  const umbral = await getDeudaBloqueoPublicacionRdCached();
  const deuda = round2Rd(numOr0(data.deudaComisionRd));
  if (publicacionBloqueadaPorDeuda(deuda, umbral)) {
    throw new HttpsError(
      "failed-precondition",
      `Publicación bloqueada: deuda de comisión RD$${deuda.toFixed(2)}. Recargá en Prepago agencia.`,
    );
  }
}

function numOr0(v: unknown): number {
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string") {
    const n = Number(v);
    if (Number.isFinite(n)) return n;
  }
  return 0;
}

export type AplicarComisionAgenciaEnTxArgs = {
  tx: Transaction;
  agenciaId: string;
  poolId: string;
  reservaId: string;
  brutoRd: number;
  comisionPct: number;
  fuente: AgenciaComisionFuente;
  uidActor: string;
  agenciaSnap: DocumentSnapshot;
};

export type AplicarComisionAgenciaResult = {
  comisionRd: number;
  netoOrganizadorRd: number;
  comisionFuente: "prepago" | "deuda" | "mixto";
  deudaComisionRd: number;
  saldoPrepagoComisionRd: number;
};

/**
 * Debita comisión del prepago agencia; el faltante pasa a deudaComisionRd.
 * Escribe ledger_agencias en la misma transacción.
 */
export function aplicarComisionAgenciaPorAsientoEnTx(
  args: AplicarComisionAgenciaEnTxArgs,
): AplicarComisionAgenciaResult {
  const {
    tx,
    agenciaId,
    poolId,
    reservaId,
    brutoRd,
    comisionPct,
    fuente,
    uidActor,
    agenciaSnap,
  } = args;

  const comisionRd = comisionRdDesdeBruto(brutoRd, comisionPct);
  const netoOrganizadorRd = round2Rd(Math.max(0, brutoRd - comisionRd));

  let saldo = round2Rd(numOr0((agenciaSnap.data() as AnyMap | undefined)?.saldoPrepagoComisionRd));
  let deuda = round2Rd(numOr0((agenciaSnap.data() as AnyMap | undefined)?.deudaComisionRd));

  let desdePrepago = 0;
  let aDeuda = 0;
  if (comisionRd <= 1e-9) {
    return {
      comisionRd: 0,
      netoOrganizadorRd,
      comisionFuente: "prepago",
      deudaComisionRd: deuda,
      saldoPrepagoComisionRd: saldo,
    };
  }

  desdePrepago = round2Rd(Math.min(saldo, comisionRd));
  aDeuda = round2Rd(Math.max(0, comisionRd - desdePrepago));
  saldo = round2Rd(saldo - desdePrepago);
  deuda = round2Rd(deuda + aDeuda);

  const bloqueada = publicacionBloqueadaPorDeuda(deuda, 0.01);

  tx.set(
    agenciaSnap.ref,
    {
      saldoPrepagoComisionRd: saldo,
      deudaComisionRd: deuda,
      publicacionBloqueada: bloqueada,
      actualizadoEn: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  const comisionFuente =
    aDeuda <= 1e-9 ? "prepago" : desdePrepago <= 1e-9 ? "deuda" : "mixto";

  const led = db().collection("ledger_agencias").doc();
  tx.set(led, {
    tipo: "comision_asiento",
    fuente,
    agenciaId: agenciaId.trim(),
    poolId,
    reservaId,
    brutoRd: round2Rd(brutoRd),
    comisionPct,
    comisionRd,
    netoOrganizadorRd,
    desdePrepagoRd: desdePrepago,
    aDeudaRd: aDeuda,
    saldoPrepagoDespues: saldo,
    deudaDespues: deuda,
    uidActor,
    createdAt: FieldValue.serverTimestamp(),
  });

  return {
    comisionRd,
    netoOrganizadorRd,
    comisionFuente,
    deudaComisionRd: deuda,
    saldoPrepagoComisionRd: saldo,
  };
}

export type RecargaAdminArgs = {
  agenciaId: string;
  montoRd: number;
  nota: string;
  uidAdmin: string;
};

/** Admin: recarga manual prepago agencia (también reduce deuda si hay). */
export async function recargarSaldoAgenciaAdmin(args: RecargaAdminArgs): Promise<AnyMap> {
  const id = args.agenciaId.trim();
  const monto = round2Rd(args.montoRd);
  if (!id) throw new HttpsError("invalid-argument", "Falta agenciaId");
  if (monto <= 0) throw new HttpsError("invalid-argument", "Monto inválido");

  const ref = agenciaRef(id);
  await ensureAgenciaDoc(id);

  return await db().runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = (snap.data() ?? {}) as AnyMap;
    let saldo = round2Rd(numOr0(data.saldoPrepagoComisionRd));
    let deuda = round2Rd(numOr0(data.deudaComisionRd));

    let aSaldo = monto;
    let pagoDeuda = 0;
    if (deuda > 1e-9) {
      pagoDeuda = round2Rd(Math.min(deuda, monto));
      deuda = round2Rd(deuda - pagoDeuda);
      aSaldo = round2Rd(monto - pagoDeuda);
    }
    saldo = round2Rd(saldo + aSaldo);

    const bloqueada = publicacionBloqueadaPorDeuda(deuda, 0.01);

    tx.set(
      ref,
      {
        saldoPrepagoComisionRd: saldo,
        deudaComisionRd: deuda,
        publicacionBloqueada: bloqueada,
        actualizadoEn: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );

    const led = db().collection("ledger_agencias").doc();
    tx.set(led, {
      tipo: "recarga_admin",
      agenciaId: id,
      montoRd: monto,
      aSaldoRd: aSaldo,
      pagoDeudaRd: pagoDeuda,
      saldoDespues: saldo,
      deudaDespues: deuda,
      nota: args.nota.trim(),
      uidAdmin: args.uidAdmin,
      createdAt: FieldValue.serverTimestamp(),
    });

    return {
      ok: true,
      agenciaId: id,
      saldoPrepagoComisionRd: saldo,
      deudaComisionRd: deuda,
      publicacionBloqueada: bloqueada,
    };
  });
}