import { randomUUID } from "node:crypto";

import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { assertTaxista } from "./intrant_admin_auth.js";
import type { AnyMap } from "./tipos.js";

const TIPOS = new Set([
  "carnet_intrant",
  "cedula",
  "licencia",
  "antecedentes",
  "antidoping",
  "seguro_vehiculo",
  "selfie_identidad",
  "cedula_identidad",
]);

const MAX_BYTES = 10 * 1024 * 1024;

function mergeCampoUrl(d: AnyMap, tipo: string, url: string): AnyMap {
  switch (tipo) {
    case "carnet_intrant":
      return {
        intrantCarnet: {
          ...((d.intrantCarnet as AnyMap) ?? {}),
          urlArchivo: url,
        },
      };
    case "cedula":
      return {
        intrantDocumentos: {
          ...((d.intrantDocumentos as AnyMap) ?? {}),
          cedula: url,
        },
      };
    case "licencia":
      return {
        intrantDocumentos: {
          ...((d.intrantDocumentos as AnyMap) ?? {}),
          licencia: {
            ...(((d.intrantDocumentos as AnyMap)?.licencia as AnyMap) ?? {}),
            url,
          },
        },
      };
    case "antecedentes":
      return {
        intrantDocumentos: {
          ...((d.intrantDocumentos as AnyMap) ?? {}),
          antecedentesPenales: {
            ...(((d.intrantDocumentos as AnyMap)?.antecedentesPenales as AnyMap) ??
              {}),
            url,
          },
        },
      };
    case "antidoping":
      return {
        intrantDocumentos: {
          ...((d.intrantDocumentos as AnyMap) ?? {}),
          antidoping: {
            ...(((d.intrantDocumentos as AnyMap)?.antidoping as AnyMap) ?? {}),
            url,
          },
        },
      };
    case "seguro_vehiculo":
      return {
        intrantVehiculo: {
          ...((d.intrantVehiculo as AnyMap) ?? {}),
          seguro: {
            ...(((d.intrantVehiculo as AnyMap)?.seguro as AnyMap) ?? {}),
            url,
          },
        },
      };
    case "selfie_identidad":
      return {
        intrantCesionCuenta: {
          ...((d.intrantCesionCuenta as AnyMap) ?? {}),
          selfieUrl: url,
          metodo: "selfie",
        },
      };
    case "cedula_identidad":
      return {
        intrantCesionCuenta: {
          ...((d.intrantCesionCuenta as AnyMap) ?? {}),
          cedulaUrl: url,
        },
      };
    default:
      return {};
  }
}

export const subirArchivoIntrantSeguro = onCall(
  { timeoutSeconds: 120, memory: "256MiB" },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "No autenticado");

    const tipo = String(request.data?.tipo ?? "").trim();
    if (!TIPOS.has(tipo)) {
      throw new HttpsError("invalid-argument", "Tipo de archivo INTRANT inválido.");
    }

    const imageBase64 = String(request.data?.imageBase64 ?? "").trim();
    if (!imageBase64) {
      throw new HttpsError("invalid-argument", "Falta la imagen.");
    }

    let buffer: Buffer;
    try {
      buffer = Buffer.from(imageBase64, "base64");
    } catch {
      throw new HttpsError("invalid-argument", "Imagen inválida (base64).");
    }
    if (buffer.length === 0 || buffer.length > MAX_BYTES) {
      throw new HttpsError("invalid-argument", "Imagen demasiado grande (máx. 10 MB).");
    }

    const db = getFirestore();
    const uData = await assertTaxista(uid);

    const ts = Date.now();
    const storagePath = `intrant_taxista/${uid}/${tipo}_${ts}.jpg`;
    const bucket = getStorage().bucket();
    const file = bucket.file(storagePath);
    const downloadToken = randomUUID();

    await file.save(buffer, {
      resumable: false,
      metadata: {
        contentType: "image/jpeg",
        metadata: {
          uid,
          tipo,
          firebaseStorageDownloadTokens: downloadToken,
        },
      },
    });

    const encodedPath = encodeURIComponent(storagePath);
    const url =
      `https://firebasestorage.googleapis.com/v0/b/${bucket.name}/o/${encodedPath}` +
      `?alt=media&token=${downloadToken}`;

    const patch = mergeCampoUrl(uData, tipo, url);
    await db.collection("usuarios").doc(uid).set(
      {
        ...patch,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );

    return { ok: true, url, storagePath, tipo };
  },
);