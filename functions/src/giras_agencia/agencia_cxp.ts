import { FieldValue, getFirestore, type Transaction } from "firebase-admin/firestore";

import { round2Rd } from "./agencia_comision_config.js";
import type { AnyMap } from "./types.js";

const db = () => getFirestore();

/** Cuenta por pagar neto a la agencia (cliente pagó a RAI: tarjeta/transferencia verificada). */
export function registrarCuentaPorPagarAgenciaEnTx(
  tx: Transaction,
  args: {
    agenciaId: string;
    poolId: string;
    reservaId: string;
    brutoRd: number;
    comisionRaiRd: number;
    netoOrganizadorRd: number;
    metodoPago: string;
  },
): string {
  const ref = db().collection("agencias_cuentas_pagar").doc();
  tx.set(ref, {
    agenciaId: args.agenciaId.trim(),
    ownerTaxistaId: args.agenciaId.trim(),
    poolId: args.poolId,
    reservaId: args.reservaId,
    brutoRd: round2Rd(args.brutoRd),
    comisionRaiRd: round2Rd(args.comisionRaiRd),
    netoOrganizadorRd: round2Rd(args.netoOrganizadorRd),
    metodoPago: args.metodoPago,
    estado: "pendiente_pago",
    liquidado: false,
    createdAt: FieldValue.serverTimestamp(),
    actualizadoEn: FieldValue.serverTimestamp(),
  });
  return ref.id;
}