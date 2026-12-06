import { FieldValue, getFirestore } from "firebase-admin/firestore";
import type { Request } from "express";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { logger } from "firebase-functions";

const db = () => getFirestore();

const TERMS_AUDIT_VERSION_DEFAULT = "v1.0-2026";

type AnyMap = Record<string, unknown>;

function normalizeRole(raw: unknown): string {
  return String(raw ?? "").trim().toLowerCase();
}

async function rolUsuario(uid: string): Promise<string> {
  const u = await db().collection("usuarios").doc(uid).get();
  const r1 = normalizeRole((u.data() as AnyMap | undefined)?.rol);
  if (r1) return r1;
  const r = await db().collection("roles").doc(uid).get();
  return normalizeRole((r.data() as AnyMap | undefined)?.rol);
}

function legalRoleDesdeRolFirestore(rol: string): "cliente" | "taxista" {
  if (rol === "taxista" || rol === "conductor") return "taxista";
  return "cliente";
}

function clientIpFromRequest(req: Request | undefined): string {
  if (!req) return "desconocida";
  const xf = req.headers["x-forwarded-for"];
  if (typeof xf === "string" && xf.trim()) {
    return xf.split(",")[0]?.trim() || "desconocida";
  }
  if (Array.isArray(xf) && xf[0]) {
    return String(xf[0]).trim();
  }
  const ip = req.ip || req.socket?.remoteAddress;
  return ip && String(ip).trim() ? String(ip).trim() : "desconocida";
}

/**
 * Registro auditable de aceptación (Ley 126-02): IP y timestamp en servidor.
 */
export const registrarAceptacionTerminosLegal = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }

  const data = (request.data ?? {}) as AnyMap;
  const termsVersion = String(
    data.termsVersion ?? TERMS_AUDIT_VERSION_DEFAULT,
  ).trim();
  if (!termsVersion) {
    throw new HttpsError("invalid-argument", "termsVersion inválido.");
  }

  const rolFs = await rolUsuario(uid);
  const role = legalRoleDesdeRolFirestore(rolFs);
  const ipAddress = clientIpFromRequest(request.rawRequest);

  try {
    await db().collection("terms_acceptances").add({
      userId: uid,
      role,
      termsVersion,
      acceptedAt: FieldValue.serverTimestamp(),
      ipAddress,
      rolFirestore: rolFs || null,
    });
  } catch (e) {
    logger.error("registrarAceptacionTerminosLegal falló", { uid, e });
    throw new HttpsError(
      "internal",
      "No se pudo registrar la aceptación de términos.",
    );
  }

  return { ok: true, role, termsVersion, ipAddress };
});