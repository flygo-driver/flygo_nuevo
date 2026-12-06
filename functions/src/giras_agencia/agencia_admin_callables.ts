import { onCall, HttpsError } from "firebase-functions/v2/https";

import { getFirestore } from "firebase-admin/firestore";

import { recargarSaldoAgenciaAdmin } from "./agencia_wallet.js";

const db = () => getFirestore();

async function assertAdmin(uid: string): Promise<void> {
  const u = await db().collection("usuarios").doc(uid).get();
  const rol = String((u.data() ?? {}).rol ?? "").trim().toLowerCase();
  if (rol !== "admin" && u.data()?.isAdmin !== true) {
    const r = await db().collection("roles").doc(uid).get();
    const r2 = String((r.data() ?? {}).rol ?? "").trim().toLowerCase();
    if (r2 !== "admin") {
      throw new HttpsError("permission-denied", "Solo admin");
    }
  }
}

/** Admin: recarga manual saldo prepago agencia (Fase 1). */
export const adminRecargarSaldoAgenciaGira = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  await assertAdmin(request.auth.uid);

  const agenciaId =
    typeof request.data?.agenciaId === "string" ? request.data.agenciaId.trim() : "";
  const montoRaw = Number(request.data?.montoRd ?? 0);
  const nota = String(request.data?.nota ?? "Recarga manual admin").trim();

  if (!agenciaId) throw new HttpsError("invalid-argument", "Falta agenciaId");

  return await recargarSaldoAgenciaAdmin({
    agenciaId,
    montoRd: montoRaw,
    nota,
    uidAdmin: request.auth.uid,
  });
});