import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { assertAdmin } from "./intrant_admin_auth.js";
import type { AnyMap } from "./tipos.js";
import { INTRANT_CONFIG_DOC } from "./tipos.js";

const db = () => getFirestore();

export async function readIntrantConfig(): Promise<AnyMap> {
  const snap = await db().doc(INTRANT_CONFIG_DOC).get();
  const d = (snap.data() ?? {}) as AnyMap;
  return {
    intrantBloqueoActivo: d.intrantBloqueoActivo === true,
    intrantFechaActivacion: d.intrantFechaActivacion ?? null,
  };
}

export const getIntrantConfig = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "No autenticado");
  }
  const cfg = await readIntrantConfig();
  return { ok: true, ...cfg };
});

export const setIntrantBloqueoActivo = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "No autenticado");
  }
  await assertAdmin(request.auth.uid);
  const activo = request.data?.intrantBloqueoActivo === true;
  await db()
    .doc(INTRANT_CONFIG_DOC)
    .set(
      {
        intrantBloqueoActivo: activo,
        intrantFechaActivacion: activo ? FieldValue.serverTimestamp() : null,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  return { ok: true, intrantBloqueoActivo: activo };
});