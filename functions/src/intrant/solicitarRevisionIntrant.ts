import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { assertTaxista } from "./intrant_admin_auth.js";
import { requisitosListosParaRevision } from "./intrant_validacion.js";

const db = () => getFirestore();

export const solicitarRevisionIntrant = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "No autenticado");

  const uData = await assertTaxista(uid);
  const faltantes = requisitosListosParaRevision(uData);
  if (faltantes.length > 0) {
    throw new HttpsError("failed-precondition", faltantes.join(" "));
  }

  await db().collection("usuarios").doc(uid).set(
    {
      intrantEstadoRevision: "en_revision",
      intrantSolicitudRevisionEn: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  return { ok: true, estado: "en_revision" };
});