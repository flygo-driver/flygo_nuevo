import type { Transaction } from "firebase-admin/firestore";

import {
  aplicarComisionAgenciaPorAsientoEnTx,
  agenciaRef,
  ensureAgenciaDocEnTx,
} from "./agencia_wallet.js";
import { registrarCuentaPorPagarAgenciaEnTx } from "./agencia_cxp.js";
import type { AgenciaComisionFuente, AnyMap } from "./types.js";

export function debeUsarAgenciaWalletEnPool(pool: AnyMap, pagosV2Global: boolean): boolean {
  if (!pagosV2Global) return false;
  return pool.girasAgenciaPagosV2 === true;
}

export type HookReservaPagadaAgenciaArgs = {
  tx: Transaction;
  pool: AnyMap;
  poolId: string;
  reservaId: string;
  reservaPatch: AnyMap;
  total: number;
  metodoPago: string;
  comisionPct: number;
  fuente: AgenciaComisionFuente;
  uidActor: string;
  aplicarSplitRecaudoCentral: boolean;
};

/**
 * Tras marcar reserva pagada/verificada: comisión agencia + CxP + campos reserva.
 * Debe llamarse dentro de la misma transacción que marcarReservaPagadaEnTx.
 */
export async function hookAgenciaTrasPagoReservaEnTx(
  args: HookReservaPagadaAgenciaArgs,
): Promise<void> {
  const ownerId = String(args.pool.ownerTaxistaId ?? "").trim();
  if (!ownerId) return;

  const agenciaNombre = String(args.pool.agenciaNombre ?? "").trim();
  ensureAgenciaDocEnTx(args.tx, ownerId, agenciaNombre || undefined);

  const agSnap = await args.tx.get(agenciaRef(ownerId));
  const aplicado = aplicarComisionAgenciaPorAsientoEnTx({
    tx: args.tx,
    agenciaId: ownerId,
    poolId: args.poolId,
    reservaId: args.reservaId,
    brutoRd: args.total,
    comisionPct: args.comisionPct,
    fuente: args.fuente,
    uidActor: args.uidActor,
    agenciaSnap: agSnap,
  });

  args.reservaPatch.comisionRaiRd = aplicado.comisionRd;
  args.reservaPatch.netoOrganizadorRd = aplicado.netoOrganizadorRd;
  args.reservaPatch.comisionAgenciaAplicadaRd = aplicado.comisionRd;
  args.reservaPatch.comisionAgenciaFuente = aplicado.comisionFuente;
  args.reservaPatch.girasAgenciaWalletV2 = true;
  args.reservaPatch.estadoPagoCliente = "pagado";

  if (args.aplicarSplitRecaudoCentral || args.metodoPago === "transferencia") {
    const cxpId = registrarCuentaPorPagarAgenciaEnTx(args.tx, {
      agenciaId: ownerId,
      poolId: args.poolId,
      reservaId: args.reservaId,
      brutoRd: args.total,
      comisionRaiRd: aplicado.comisionRd,
      netoOrganizadorRd: aplicado.netoOrganizadorRd,
      metodoPago: args.metodoPago,
    });
    args.reservaPatch.cuentaPagarAgenciaId = cxpId;
  }
}