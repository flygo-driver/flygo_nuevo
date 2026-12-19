import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { assertTaxista } from "./intrant_admin_auth.js";
import {
  cesionDesdeUsuario,
  identidadEnviada,
  normalizarNombre,
} from "./intrant_validacion.js";
import type { AnyMap } from "./tipos.js";

const db = () => getFirestore();

export const verificarIdentidadTaxista = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "No autenticado");

  const nombreDeclarado = String(request.data?.nombreDeclaradoCedula ?? "").trim();
  if (nombreDeclarado.length < 3) {
    throw new HttpsError("invalid-argument", "Indica tu nombre como en la cédula.");
  }

  const uData = await assertTaxista(uid);
  const cesion = cesionDesdeUsuario(uData);
  if (!identidadEnviada({ ...cesion, nombreDeclaradoCedula: nombreDeclarado })) {
    throw new HttpsError(
      "failed-precondition",
      "Sube selfie y foto de cédula antes de verificar.",
    );
  }

  const nombrePerfil = String(uData.nombre ?? uData.displayName ?? "").trim();
  const declaradoNorm = normalizarNombre(nombreDeclarado);
  const perfilNorm = normalizarNombre(nombrePerfil);
  if (perfilNorm.length > 2 && declaradoNorm !== perfilNorm) {
    throw new HttpsError(
      "failed-precondition",
      "El nombre declarado no coincide con tu perfil. Actualiza tu nombre o corrige la cédula.",
    );
  }

  const patch: AnyMap = {
    intrantCesionCuenta: {
      ...(uData.intrantCesionCuenta as AnyMap),
      nombreDeclaradoCedula: nombreDeclarado,
      metodo: "selfie",
      verificado: false,
      estado: "pendiente_aprobacion",
      fechaVerificacion: FieldValue.serverTimestamp(),
    },
    intrantEstadoRevision: "pendiente_aprobacion",
    updatedAt: FieldValue.serverTimestamp(),
  };

  await db().collection("usuarios").doc(uid).set(patch, { merge: true });

  return { ok: true, estado: "pendiente_aprobacion" };
});