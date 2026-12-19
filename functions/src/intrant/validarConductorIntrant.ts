import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { assertAdmin } from "./intrant_admin_auth.js";
import { evaluarCumplimientoIntrant } from "./intrant_validacion.js";
import type { AnyMap } from "./tipos.js";

const db = () => getFirestore();

export const validarConductorIntrant = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  await assertAdmin(request.auth.uid);

  const taxistaUid = String(request.data?.taxistaUid ?? "").trim();
  if (!taxistaUid) throw new HttpsError("invalid-argument", "Falta taxistaUid");

  const ref = db().collection("usuarios").doc(taxistaUid);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError("not-found", "Conductor no encontrado");
  const d = (snap.data() ?? {}) as AnyMap;

  const { cumple, errores } = evaluarCumplimientoIntrant(d);
  await ref.set(
    {
      intrantCumple: cumple,
      intrantCumpleErrores: errores,
      intrantValidadoEn: FieldValue.serverTimestamp(),
      intrantEstadoRevision: cumple ? "aprobado" : "incompleto",
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  return { ok: true, intrantCumple: cumple, errores };
});