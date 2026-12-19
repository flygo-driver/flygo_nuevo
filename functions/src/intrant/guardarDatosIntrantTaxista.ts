import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { assertTaxista } from "./intrant_admin_auth.js";
import type { AnyMap } from "./tipos.js";
import { asMap } from "./tipos.js";

const db = () => getFirestore();

function pickMap(v: unknown): AnyMap {
  return asMap(v);
}

export const guardarDatosIntrantTaxista = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "No autenticado");
  await assertTaxista(uid);

  const carnet = pickMap(request.data?.intrantCarnet);
  const documentos = pickMap(request.data?.intrantDocumentos);
  const vehiculo = pickMap(request.data?.intrantVehiculo);

  const ref = db().collection("usuarios").doc(uid);
  const snap = await ref.get();
  const prev = (snap.data() ?? {}) as AnyMap;

  let intrantDocumentosPatch: AnyMap | undefined;
  let intrantVehiculoPatch: AnyMap | undefined;

  if (Object.keys(documentos).length > 0) {
    intrantDocumentosPatch = {
      ...pickMap(prev.intrantDocumentos),
      ...documentos,
    };
    if (documentos.licencia) {
      intrantDocumentosPatch.licencia = {
        ...pickMap(pickMap(prev.intrantDocumentos).licencia),
        ...pickMap(documentos.licencia),
      };
    }
    if (documentos.antecedentesPenales) {
      intrantDocumentosPatch.antecedentesPenales = {
        ...pickMap(pickMap(prev.intrantDocumentos).antecedentesPenales),
        ...pickMap(documentos.antecedentesPenales),
      };
    }
    if (documentos.antidoping) {
      intrantDocumentosPatch.antidoping = {
        ...pickMap(pickMap(prev.intrantDocumentos).antidoping),
        ...pickMap(documentos.antidoping),
      };
    }
  }
  if (Object.keys(vehiculo).length > 0) {
    intrantVehiculoPatch = { ...pickMap(prev.intrantVehiculo), ...vehiculo };
    if (vehiculo.seguro) {
      intrantVehiculoPatch.seguro = {
        ...pickMap(pickMap(prev.intrantVehiculo).seguro),
        ...pickMap(vehiculo.seguro),
      };
    }
  }

  const patch: AnyMap = {
    updatedAt: FieldValue.serverTimestamp(),
  };

  if (Object.keys(carnet).length > 0) {
    patch.intrantCarnet = { ...pickMap(prev.intrantCarnet), ...carnet };
  }
  if (intrantDocumentosPatch) {
    patch.intrantDocumentos = intrantDocumentosPatch;
  }
  if (intrantVehiculoPatch) {
    patch.intrantVehiculo = intrantVehiculoPatch;
  }

  if (
    !patch.intrantCarnet &&
    !patch.intrantDocumentos &&
    !patch.intrantVehiculo
  ) {
    throw new HttpsError("invalid-argument", "No hay datos INTRANT para guardar.");
  }

  await ref.set(patch, { merge: true });
  return { ok: true };
});