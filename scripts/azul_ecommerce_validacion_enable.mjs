#!/usr/bin/env node
/**
 * Activa validación AZUL E-Commerce (sandbox) SIN encender tarjeta para todo el público.
 *
 * Uso:
 *   node scripts/azul_ecommerce_validacion_enable.mjs --dry-run
 *   node scripts/azul_ecommerce_validacion_enable.mjs --apply --uid <firebaseUid>
 *
 * Requiere: GOOGLE_APPLICATION_CREDENTIALS o `firebase login` + proyecto flygo-rd.
 */
import { createRequire } from "module";
import path from "path";
import { fileURLToPath } from "url";

const repoRoot = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const require = createRequire(path.join(repoRoot, "functions", "package.json"));
const { initializeApp, getApps } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");

const args = process.argv.slice(2);
const dryRun = args.includes("--dry-run") || !args.includes("--apply");
const uidIdx = args.indexOf("--uid");
const uid = uidIdx >= 0 ? String(args[uidIdx + 1] ?? "").trim() : "";

function initAdmin() {
  if (getApps().length) return;
  try {
    initializeApp({ projectId: process.env.GCLOUD_PROJECT ?? "flygo-rd" });
  } catch (e) {
    console.error("No se pudo inicializar Firebase Admin:", e.message);
    process.exit(1);
  }
}

const financePatch = {
  pagosConTarjetaAzulHabilitados: false,
  recargaPrepagoAzulHabilitados: false,
  azulEcommerceValidacionActiva: true,
  azulEcommerceValidacionNotas:
    "Validación Servicios Digitales Popular (AZUL). Sandbox: AZUL_ENV=sandbox en Functions.",
  azulEcommerceValidacionActualizadoEn: FieldValue.serverTimestamp(),
};

async function main() {
  initAdmin();
  const db = getFirestore();
  const financeRef = db.collection("config").doc("finance");
  const before = (await financeRef.get()).data() ?? {};

  console.log("--- config/finance (antes) ---");
  console.log(JSON.stringify({
    pagosConTarjetaAzulHabilitados: before.pagosConTarjetaAzulHabilitados,
    azulEcommerceValidacionActiva: before.azulEcommerceValidacionActiva,
    azulEcommerceValidacionUids: before.azulEcommerceValidacionUids,
  }, null, 2));

  const uids = Array.isArray(before.azulEcommerceValidacionUids)
    ? [...before.azulEcommerceValidacionUids.map((x) => String(x).trim()).filter(Boolean)]
    : [];
  if (uid && !uids.includes(uid)) uids.push(uid);

  const patch = { ...financePatch, azulEcommerceValidacionUids: uids };

  console.log("\n--- patch propuesto ---");
  console.log(JSON.stringify(patch, null, 2));

  if (dryRun) {
    console.log("\n[DRY-RUN] Ejecutá con --apply para escribir en Firestore.");
    if (!uid) {
      console.log("Tip: --uid <Firebase Auth UID> del cliente de prueba para AZUL.");
    }
    return;
  }

  await financeRef.set(patch, { merge: true });
  console.log("\n[OK] config/finance actualizado.");

  if (uid) {
    await db.collection("usuarios").doc(uid).set(
      {
        azulEcommerceValidacion: true,
        azulEcommerceValidacionNota: "Usuario habilitado para certificación AZUL sandbox",
        azulEcommerceValidacionEn: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    console.log(`[OK] usuarios/${uid} → azulEcommerceValidacion: true`);
  }

  console.log(`
Siguiente en Cloud Functions (manual):
  AZUL_ENV=sandbox
  AZUL_STORE_ID / AZUL_AUTH_KEY en Secret Manager
  firebase deploy --only functions:azulCreatePaymentSession,functions:azulVerifyPayment,functions:azulWebhook,functions:azulPaymentLaunch,functions:azulReturnApproved,functions:azulReturnDeclined,functions:azulReturnCancel,functions:azulCreateRecargaTaxistaSession

Hosting (landing E-Commerce):
  flutter build web --release
  firebase deploy --only hosting
`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});