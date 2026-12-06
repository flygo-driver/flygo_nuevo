import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
// eslint-disable-next-line @typescript-eslint/no-require-imports
// Archiver es CJS; invocación tipada en runtime.
// eslint-disable-next-line @typescript-eslint/no-explicit-any
const archiver = require("archiver") as any;
import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { logger } from "firebase-functions";

import { logAdminAudit } from "./audit.js";
import {
  extensionPermitida606,
  nombreAdjunto606,
  validarNcfGasto,
  validarRncOCedulaProveedor,
} from "./gastos_fiscales_606_validacion.js";

const db = () => getFirestore();
const bucket = () => getStorage().bucket();

type AnyMap = Record<string, unknown>;

const RETENCION_ANIOS = 10;
const MAX_ADJUNTO_BYTES = 15 * 1024 * 1024;

function roleFromData(data: AnyMap | undefined): string {
  const raw = String(data?.rol ?? "").trim().toLowerCase();
  return raw === "administrador" ? "admin" : raw;
}

async function getRole(uid: string): Promise<string> {
  const u = await db().collection("usuarios").doc(uid).get();
  const r1 = roleFromData(u.data() as AnyMap | undefined);
  if (r1) return r1;
  const r = await db().collection("roles").doc(uid).get();
  return roleFromData(r.data() as AnyMap | undefined);
}

async function assertAdmin(uid: string): Promise<void> {
  const role = await getRole(uid);
  if (role !== "admin") {
    throw new HttpsError("permission-denied", "Solo administradores.");
  }
}

function retentionUntilFrom(now: Date): Timestamp {
  const d = new Date(now);
  d.setFullYear(d.getFullYear() + RETENCION_ANIOS);
  return Timestamp.fromDate(d);
}

function storagePath606(fileName: string, anio: number): string {
  return `fiscal_606/${anio}/${fileName}`;
}

async function assertAdjuntoExiste(path: string, minBytes = 1): Promise<void> {
  const f = bucket().file(path);
  const [exists] = await f.exists();
  if (!exists) {
    throw new HttpsError(
      "failed-precondition",
      "Sube el comprobante fiscal antes de registrar el gasto.",
    );
  }
  const [meta] = await f.getMetadata();
  const size = Number(meta.size ?? 0);
  if (!Number.isFinite(size) || size < minBytes) {
    throw new HttpsError("failed-precondition", "El archivo adjunto está vacío.");
  }
  if (size > MAX_ADJUNTO_BYTES) {
    throw new HttpsError(
      "failed-precondition",
      "El archivo supera el tamaño máximo permitido.",
    );
  }
}

/**
 * Registra gasto 606 solo si el adjunto ya existe en Storage (obligatorio).
 */
export const registrarGastoFiscal606 = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "No autenticado.");
  }
  const uid = request.auth.uid;
  await assertAdmin(uid);

  const data = (request.data ?? {}) as AnyMap;
  const rnc = validarRncOCedulaProveedor(data.rncProveedor);
  if (!rnc.ok) {
    throw new HttpsError("invalid-argument", rnc.error ?? "RNC inválido.");
  }
  const ncf = validarNcfGasto(data.ncfGasto);
  if (!ncf.ok) {
    throw new HttpsError("invalid-argument", ncf.error ?? "NCF inválido.");
  }

  const razonSocial = String(data.razonSocial ?? "").trim();
  const concepto = String(data.concepto ?? "").trim();
  if (!razonSocial || !concepto) {
    throw new HttpsError(
      "invalid-argument",
      "Razón social y concepto son obligatorios.",
    );
  }

  const montoSinItbis = Number(data.montoSinItbis);
  const itbisPagado = Number(data.itbisPagado);
  if (!Number.isFinite(montoSinItbis) || montoSinItbis <= 0) {
    throw new HttpsError("invalid-argument", "Monto sin ITBIS inválido.");
  }
  if (!Number.isFinite(itbisPagado) || itbisPagado < 0) {
    throw new HttpsError("invalid-argument", "ITBIS pagado inválido.");
  }

  const fechaStr = String(data.fechaIso ?? "").trim();
  const fecha = fechaStr ? new Date(fechaStr) : new Date();
  if (Number.isNaN(fecha.getTime())) {
    throw new HttpsError("invalid-argument", "Fecha inválida.");
  }

  const adjuntoStoragePath = String(data.adjuntoStoragePath ?? "").trim();
  if (!adjuntoStoragePath.startsWith("fiscal_606/")) {
    throw new HttpsError(
      "invalid-argument",
      "adjuntoStoragePath inválido (prefijo fiscal_606/).",
    );
  }

  const contentType = String(data.adjuntoContentType ?? "").trim();
  const adjuntoFileName = String(data.adjuntoFileName ?? "").trim();
  const ext = extensionPermitida606(contentType, adjuntoFileName);
  if (!ext) {
    throw new HttpsError(
      "invalid-argument",
      "Adjunto debe ser JPG, PNG, PDF o XML.",
    );
  }

  await assertAdjuntoExiste(adjuntoStoragePath);

  const now = new Date();
  const doc = await db().collection("gastos_fiscales").add({
    fecha: Timestamp.fromDate(
      new Date(fecha.getFullYear(), fecha.getMonth(), fecha.getDate()),
    ),
    rncProveedor: rnc.normalizado,
    razonSocial,
    ncfGasto: ncf.normalizado,
    concepto,
    montoSinItbis: Math.round(montoSinItbis * 100) / 100,
    itbisPagado: Math.round(itbisPagado * 100) / 100,
    createdAt: FieldValue.serverTimestamp(),
    createdByUid: uid,
    adjuntoStoragePath,
    adjuntoFileName,
    adjuntoContentType: contentType || `application/${ext}`,
    adjuntoUploadedAt: FieldValue.serverTimestamp(),
    retentionUntil: retentionUntilFrom(now),
  });

  logAdminAudit({
    action: "registrar_gasto_606",
    actorUid: uid,
    resourceType: "gastos_fiscales",
    resourceId: doc.id,
    metadata: {
      ncf: ncf.normalizado,
      path: adjuntoStoragePath,
    },
  });

  return { ok: true, gastoId: doc.id };
});

/**
 * Empaqueta adjuntos 606 del mes en ZIP (auditoría DGII).
 */
export const descargarAdjuntos606Zip = onCall(
  { timeoutSeconds: 300, memory: "1GiB" },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "No autenticado.");
    }
    const uid = request.auth.uid;
    await assertAdmin(uid);

    const anio = Number(request.data?.anio);
    const mes = Number(request.data?.mes);
    if (!Number.isInteger(anio) || !Number.isInteger(mes) || mes < 1 || mes > 12) {
      throw new HttpsError("invalid-argument", "anio/mes inválidos.");
    }

    const start = new Date(anio, mes - 1, 1);
    const end = new Date(anio, mes, 0, 23, 59, 59, 999);
    const snap = await db()
      .collection("gastos_fiscales")
      .where("fecha", ">=", Timestamp.fromDate(start))
      .where("fecha", "<=", Timestamp.fromDate(end))
      .get();

    const conAdjunto = snap.docs.filter((d) => {
      const p = String((d.data() as AnyMap).adjuntoStoragePath ?? "").trim();
      return p.startsWith("fiscal_606/");
    });

    if (conAdjunto.length === 0) {
      throw new HttpsError(
        "failed-precondition",
        "No hay gastos con adjunto en el período.",
      );
    }

    const yyyymm = `${anio}${String(mes).padStart(2, "0")}`;
    const zipPath = `admin_reports/${uid}/${Date.now()}_606_${yyyymm}.zip`;
    const zipFile = bucket().file(zipPath);
    const writeStream = zipFile.createWriteStream({
      resumable: false,
      metadata: {
        contentType: "application/zip",
        cacheControl: "private, max-age=0, no-transform",
      },
    });

    const archive = archiver("zip", { zlib: { level: 6 } });
    archive.pipe(writeStream);

    for (const doc of conAdjunto) {
      const g = doc.data() as AnyMap;
      const path = String(g.adjuntoStoragePath ?? "");
      const name =
        String(g.adjuntoFileName ?? "").trim() ||
        path.split("/").pop() ||
        `${doc.id}.bin`;
      try {
        const [buf] = await bucket().file(path).download();
        archive.append(buf, { name });
      } catch (e) {
        logger.warn("ZIP 606: archivo faltante", { path, e });
      }
    }

    await archive.finalize();
    await new Promise<void>((resolve, reject) => {
      writeStream.on("finish", () => resolve());
      writeStream.on("error", reject);
    });

    const expiresAt = Date.now() + 60 * 60 * 1000;
    const [url] = await zipFile.getSignedUrl({
      action: "read",
      expires: expiresAt,
    });

    logAdminAudit({
      action: "descargar_zip_606",
      actorUid: uid,
      resourceType: "admin_report",
      resourceId: zipPath,
      metadata: { anio, mes, archivos: conAdjunto.length },
    });

    return {
      ok: true,
      downloadUrl: url,
      expiresAt,
      archivoCount: conAdjunto.length,
    };
  },
);

export { nombreAdjunto606, storagePath606 };