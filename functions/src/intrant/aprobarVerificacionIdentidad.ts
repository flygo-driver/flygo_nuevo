import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { assertAdmin } from "./intrant_admin_auth.js";
import type { AnyMap } from "./tipos.js";

const db = () => getFirestore();

export const aprobarVerificacionIdentidad = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  await assertAdmin(request.auth.uid);

  const taxistaUid = String(request.data?.taxistaUid ?? "").trim();
  if (!taxistaUid) throw new HttpsError("invalid-argument", "Falta taxistaUid");

  const aprobar = request.data?.aprobar !== false;
  const motivo =
    typeof request.data?.motivoRechazo === "string"
      ? request.data.motivoRechazo.trim()
      : "";

  const ref = db().collection("usuarios").doc(taxistaUid);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError("not-found", "Conductor no encontrado");
  const prev = (snap.data()?.intrantCesionCuenta ?? {}) as AnyMap;

  const patch: AnyMap = {
    intrantCesionCuenta: {
      ...prev,
      verificado: aprobar,
      estado: aprobar ? "aprobado" : "rechazado",
      fechaVerificacion: FieldValue.serverTimestamp(),
      ...(aprobar ? {} : { motivoRechazo: motivo || "Rechazado por administración" }),
    },
    intrantEstadoRevision: aprobar ? "identidad_aprobada" : "identidad_rechazada",
    updatedAt: FieldValue.serverTimestamp(),
  };

  await ref.set(patch, { merge: true });
  return { ok: true, aprobar };
});