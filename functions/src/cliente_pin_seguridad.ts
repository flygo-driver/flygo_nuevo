import { createHash } from "crypto";
import { FieldValue, getFirestore } from "firebase-admin/firestore";

type AnyMap = Record<string, unknown>;

const db = () => getFirestore();

function onlyDigits(value: unknown): string {
  return String(value ?? "").replace(/\D/g, "").trim();
}

/** Mismo algoritmo que `lib/utils/cliente_pin_seguridad.dart`. */
export function pinDeterministicoDesdeUid(uid: string): string {
  const u = uid.trim();
  if (!u) {
    return String(100000 + Math.floor(Math.random() * 900000));
  }
  const hash = createHash("sha256").update(u).digest();
  const n = hash.readUInt32BE(0);
  return String(100000 + (n % 900000));
}

export function resolverPinCliente(uid: string, userData?: AnyMap): string {
  const fromUser = onlyDigits(userData?.pinAbordajeSeguridad);
  if (fromUser.length === 6) return fromUser;
  return pinDeterministicoDesdeUid(uid);
}

/** Persiste el PIN del cliente la primera vez (merge en usuario). */
export async function ensurePinAbordajeClienteEnUsuario(
  uid: string,
  userData: AnyMap | undefined,
): Promise<string> {
  const pin = resolverPinCliente(uid, userData);
  const existente = onlyDigits(userData?.pinAbordajeSeguridad);
  if (existente.length === 6) return existente;
  await db()
    .collection("usuarios")
    .doc(uid)
    .set(
      {
        pinAbordajeSeguridad: pin,
        pinAbordajeSeguridadEn: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
        actualizadoEn: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  return pin;
}