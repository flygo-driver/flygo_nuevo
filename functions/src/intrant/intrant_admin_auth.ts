import { getFirestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

import type { AnyMap } from "./tipos.js";

const db = () => getFirestore();

function roleFromUserDoc(data: AnyMap | undefined): string {
  const rol = data?.rol;
  return typeof rol === "string" ? rol : "";
}

export async function getRole(uid: string): Promise<string> {
  const snap = await db().collection("usuarios").doc(uid).get();
  const uData = snap.data() as AnyMap | undefined;
  let rolUsuario = roleFromUserDoc(uData).trim().toLowerCase();
  if (rolUsuario === "administrador") rolUsuario = "admin";
  if (rolUsuario === "admin") return "admin";
  if (uData?.isAdmin === true || uData?.admin === true) return "admin";
  if (rolUsuario) return rolUsuario;

  const rolSnap = await db().collection("roles").doc(uid).get();
  const rolRaw = String((rolSnap.data() as AnyMap | undefined)?.rol ?? "")
    .trim()
    .toLowerCase();
  if (rolRaw === "administrador") return "admin";
  return rolRaw;
}

export async function assertAdmin(uid: string): Promise<void> {
  const roleNorm = String(await getRole(uid) ?? "").trim().toLowerCase();
  if (roleNorm !== "admin") {
    throw new HttpsError("permission-denied", "Solo administradores");
  }
}

export async function assertTaxista(uid: string): Promise<AnyMap> {
  const snap = await db().collection("usuarios").doc(uid).get();
  if (!snap.exists) {
    throw new HttpsError("not-found", "Usuario no encontrado");
  }
  const d = (snap.data() ?? {}) as AnyMap;
  const rol = String(d.rol ?? "").trim().toLowerCase();
  if (rol !== "taxista" && rol !== "driver") {
    throw new HttpsError("permission-denied", "Solo conductores");
  }
  return d;
}