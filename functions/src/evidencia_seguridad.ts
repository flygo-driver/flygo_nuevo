import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { HttpsError, onCall } from "firebase-functions/v2/https";

const db = () => getFirestore();
const MAX_DURACION_SEG = 10;
const STORAGE_PREFIX = "evidencias_viajes/";

function esClienteDelViaje(data: Record<string, unknown>, uid: string): boolean {
  const u = String(data.uidCliente ?? "").trim();
  const c = String(data.clienteId ?? "").trim();
  if (u && u === uid) return true;
  if (c && c === uid) return true;
  return false;
}

function uidTaxistaDeViaje(data: Record<string, unknown>): string {
  return String(data.uidTaxista ?? data.taxistaId ?? "").trim();
}

function viajeCanceladoOCompletado(data: Record<string, unknown>): boolean {
  if (data.completado === true) return true;
  const est = String(data.estado ?? "").trim().toLowerCase();
  return est.includes("cancel") || est === "completado" || est === "finalizado";
}

export function storagePathEsperado(viajeId: string, clienteId: string): string {
  const vid = viajeId.trim();
  const uid = clienteId.trim();
  if (!vid || !uid) return "";
  return `${STORAGE_PREFIX}${vid}/${uid}.mp4`;
}

export function normalizarStoragePath(
  viajeId: string,
  clienteId: string,
  storagePathIn: string,
): string {
  const esperado = storagePathEsperado(viajeId, clienteId);
  const path = storagePathIn.trim().replace(/^\/+/, "");
  if (path === esperado) return path;
  return "";
}

/**
 * Registra evidencia de seguridad tras subida a Storage (cliente).
 */
export const registrarEvidenciaSeguridad = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }

  const raw = request.data ?? {};
  const viajeId = typeof raw.viajeId === "string" ? raw.viajeId.trim() : "";
  const storagePathIn =
    typeof raw.storagePath === "string" ? raw.storagePath.trim() : "";
  const duracionRaw = raw.duracionSegundos;
  const duracionSegundos =
    typeof duracionRaw === "number" && Number.isFinite(duracionRaw)
      ? duracionRaw
      : Number.NaN;

  if (!viajeId) {
    throw new HttpsError("invalid-argument", "Falta viajeId.");
  }
  if (!storagePathIn) {
    throw new HttpsError("invalid-argument", "Falta storagePath.");
  }
  if (
    !Number.isFinite(duracionSegundos) ||
    duracionSegundos <= 0 ||
    duracionSegundos > MAX_DURACION_SEG + 0.25
  ) {
    throw new HttpsError(
      "invalid-argument",
      "duracionSegundos inválida (máx. 10 s).",
    );
  }

  const storagePath = normalizarStoragePath(viajeId, uid, storagePathIn);
  if (!storagePath) {
    throw new HttpsError(
      "invalid-argument",
      "Ruta de video inválida.",
    );
  }

  const viajeSnap = await db().collection("viajes").doc(viajeId).get();
  if (!viajeSnap.exists) {
    throw new HttpsError("not-found", "El viaje no existe.");
  }
  const viaje = viajeSnap.data()! as Record<string, unknown>;

  if (!esClienteDelViaje(viaje, uid)) {
    throw new HttpsError(
      "permission-denied",
      "Solo el pasajero del viaje puede enviar evidencia.",
    );
  }
  if (viajeCanceladoOCompletado(viaje)) {
    throw new HttpsError(
      "failed-precondition",
      "El viaje ya finalizó; no se puede adjuntar evidencia.",
    );
  }

  const taxistaId = uidTaxistaDeViaje(viaje);
  const bucket = getStorage().bucket();
  const file = bucket.file(storagePath);
  const [exists] = await file.exists();
  if (!exists) {
    throw new HttpsError(
      "failed-precondition",
      "No se encontró el video en Storage.",
    );
  }

  const [meta] = await file.getMetadata();
  const sizeBytes =
    typeof meta.size === "string"
      ? Number.parseInt(meta.size, 10)
      : typeof meta.size === "number"
        ? meta.size
        : 0;

  let urlVideo =
    typeof raw.urlVideo === "string" ? raw.urlVideo.trim() : "";
  if (!urlVideo) {
    const [signed] = await file.getSignedUrl({
      action: "read",
      expires: Date.now() + 7 * 24 * 60 * 60 * 1000,
    });
    urlVideo = signed;
  }

  const consentimiento =
    raw.consentimientoLey17213 === true ||
    raw.consentimientoLey17213 === "true";

  if (!consentimiento) {
    throw new HttpsError(
      "failed-precondition",
      "Se requiere consentimiento Ley 172-13.",
    );
  }

  const ref = db().collection("reportes_seguridad").doc();
  await ref.set({
    id: ref.id,
    viajeId,
    clienteId: uid,
    taxistaId,
    fecha: FieldValue.serverTimestamp(),
    urlVideo,
    storagePath,
    estado: "pendiente",
    consentimientoLey17213: true,
    consentimientoEn: FieldValue.serverTimestamp(),
    duracionSegundos: Math.round(duracionSegundos * 10) / 10,
    mimeType: meta.contentType ?? "video/mp4",
    sizeBytes: Number.isFinite(sizeBytes) ? sizeBytes : 0,
    creadoEn: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  });

  return { ok: true, reporteId: ref.id };
});
