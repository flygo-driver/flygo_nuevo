import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { logger } from "firebase-functions";

import { assertAdmin } from "./intrant_admin_auth.js";
import type { AnyMap } from "./tipos.js";
import { asString } from "./tipos.js";

const PERIODO_RX = /^\d{4}-Q[1-4]$/;

const CSV_HEADER =
  "Cedula,Nombre,Licencia,Placa,Chasis,Seguro,CarnetIntrant,Vencimiento";

const MSJ_SIN_TAXISTAS =
  "Aún no hay taxistas con INTRANT cumplido para generar el padrón";

const MSJ_STORAGE =
  "No se pudo subir el archivo a Storage. Verifica permisos de la cuenta de servicio.";

function csvEscape(v: string): string {
  if (/[",\n\r]/.test(v)) return `"${v.replace(/"/g, '""')}"`;
  return v;
}

function periodoPorDefecto(): string {
  const d = new Date();
  const q = Math.floor(d.getMonth() / 3) + 1;
  return `${d.getFullYear()}-Q${q}`;
}

function sanitizarPeriodo(periodo: string): string {
  return periodo.replace(/[^0-9Q-]/g, "");
}

function esErrorStorage(err: unknown): boolean {
  const e = err as { code?: number | string; message?: string; name?: string };
  const code = e?.code;
  const msg = String(e?.message ?? "").toLowerCase();
  if (code === 403 || code === 404) return true;
  if (e?.name === "SigningError") return true;
  if (msg.includes("permission") || msg.includes("signblob")) return true;
  if (msg.includes("bucket") && msg.includes("not exist")) return true;
  return false;
}

function filaPadron(docId: string, d: AnyMap): string {
  const carnet = (d.intrantCarnet ?? {}) as AnyMap;
  const veh = (d.intrantVehiculo ?? {}) as AnyMap;
  const docs = (d.intrantDocumentos ?? {}) as AnyMap;
  const lic = (docs.licencia ?? {}) as AnyMap;
  const seguro = (veh.seguro ?? {}) as AnyMap;

  const cedula =
    asString(docs.cedula) ||
    asString(d.cedula) ||
    asString(d.cedulaIdentidad);

  const vencimiento =
    asString(carnet.fechaVencimiento) || asString(lic.vencimiento);

  return [
    csvEscape(cedula),
    csvEscape(asString(d.nombre)),
    csvEscape(asString(lic.numero)),
    csvEscape(asString(veh.placa)),
    csvEscape(asString(veh.chasis)),
    csvEscape(asString(seguro.poliza)),
    csvEscape(asString(carnet.numero)),
    csvEscape(vencimiento),
  ].join(",");
}

export const generarPadronIntrant = onCall(
  { timeoutSeconds: 300, memory: "512MiB" },
  async (request) => {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
    const adminUid = request.auth.uid;
    await assertAdmin(adminUid);

    let periodo = String(request.data?.periodo ?? "").trim();
    if (!periodo) periodo = periodoPorDefecto();
    if (!PERIODO_RX.test(periodo)) {
      throw new HttpsError(
        "invalid-argument",
        'Período inválido. Use formato "2026-Q4".',
      );
    }
    const periodoSafe = sanitizarPeriodo(periodo);
    const soloCumplen = request.data?.soloCumplen !== false;

    try {
      const db = getFirestore();
      const qs = await db
        .collection("usuarios")
        .where("rol", "in", ["taxista", "driver"])
        .limit(2000)
        .get();

      const dataRows: string[] = [];
      for (const doc of qs.docs) {
        const d = doc.data() as AnyMap;
        if (soloCumplen && d.intrantCumple !== true) continue;
        dataRows.push(filaPadron(doc.id, d));
      }

      if (dataRows.length === 0) {
        return {
          ok: false,
          mensaje: MSJ_SIN_TAXISTAS,
          periodo: periodoSafe,
          filas: 0,
        };
      }

      const csv = [CSV_HEADER, ...dataRows].join("\n");
      const ts = new Date().toISOString().replace(/[:.]/g, "-");
      const path = `intrant_padrones/padron_${periodoSafe}_${ts}.csv`;

      const bucket = getStorage().bucket();
      try {
        await bucket.file(path).save(csv, {
          resumable: false,
          metadata: { contentType: "text/csv; charset=utf-8" },
        });
      } catch (err) {
        logger.error("generarPadronIntrant storage save", err);
        return { ok: false, mensaje: MSJ_STORAGE, periodo: periodoSafe };
      }

      let signedUrl = "";
      try {
        const [url] = await bucket.file(path).getSignedUrl({
          action: "read",
          expires: Date.now() + 60 * 60 * 1000,
        });
        signedUrl = url;
      } catch (err) {
        logger.warn("generarPadronIntrant getSignedUrl", err);
        if (esErrorStorage(err)) {
          return {
            ok: false,
            mensaje:
              "El padrón se guardó en Storage, pero no se pudo generar el enlace de descarga. En IAM, asigne «Service Account Token Creator» a la cuenta 237301602510-compute@developer.gserviceaccount.com (permiso signBlob).",
            periodo: periodoSafe,
            storagePath: path,
            filas: dataRows.length,
          };
        }
        throw err;
      }

      const filas = dataRows.length;
      const historialRef = db.collection("intrant_padrones_historial").doc();
      await historialRef.set({
        periodo: periodoSafe,
        storagePath: path,
        downloadUrl: signedUrl,
        filas,
        createdAt: FieldValue.serverTimestamp(),
        adminUid,
      });

      return {
        ok: true,
        storagePath: path,
        filas,
        downloadUrl: signedUrl,
        historialId: historialRef.id,
        periodo: periodoSafe,
      };
    } catch (err) {
      logger.error("generarPadronIntrant", err);
      const msg = String((err as Error)?.message ?? "");
      if (msg.includes("requires an index")) {
        return {
          ok: false,
          mensaje:
            "Falta un índice en Firestore. Revise los logs de la función para el enlace de creación.",
        };
      }
      if (esErrorStorage(err)) {
        return { ok: false, mensaje: MSJ_STORAGE, periodo: periodoSafe };
      }
      return {
        ok: false,
        mensaje:
          "No se pudo generar el padrón. Inténtelo de nuevo o contacte a soporte.",
        periodo: periodoSafe,
      };
    }
  },
);