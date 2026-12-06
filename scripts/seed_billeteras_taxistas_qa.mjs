/**
 * Inyecta documentos de prueba en `billeteras_taxistas` (QA billetera conductor).
 *
 * Uso (recomendado con el UID del taxista logueado en el celular conductor):
 *   gcloud auth application-default login
 *   node scripts/seed_billeteras_taxistas_qa.mjs --uid <TAXISTA_UID>
 *
 * Escenarios:
 *   A = saldoNetoFinal +850 (verde)
 *   B = saldoNetoFinal -177 (naranja; ej. 1 viaje efectivo RD$1000)
 *   C = saldoNetoFinal 0 (al día)
 *
 *   node scripts/seed_billeteras_taxistas_qa.mjs --uid <UID> --escenario A
 */
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

import { authHelpText } from "./firestore_seed_auth.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(
  path.join(__dirname, "..", "functions", "package.json"),
);
const admin = require("firebase-admin");

const COLECCION = "billeteras_taxistas";
const projectId = process.env.FIREBASE_PROJECT_ID || "flygo-rd";

/** saldoNetoFinal = saldoTarjeta - deudaEfectivo (redondeo 2 decimales). */
const ESCENARIOS = {
  A: { saldoTarjeta: 850, deudaEfectivo: 0, saldoNetoFinal: 850, nota: "A favor" },
  B: { saldoTarjeta: 0, deudaEfectivo: 177, saldoNetoFinal: -177, nota: "Pendiente (comisión+ITBIS 1000 RD)" },
  C: { saldoTarjeta: 0, deudaEfectivo: 0, saldoNetoFinal: 0, nota: "Al día" },
};

function parseArgs(argv) {
  let uid = "";
  let escenario = "A";
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--uid" && argv[i + 1]) {
      uid = String(argv[++i]).trim();
    } else if (a === "--escenario" && argv[i + 1]) {
      escenario = String(argv[++i]).trim().toUpperCase();
    } else if (a === "--help" || a === "-h") {
      return { help: true };
    }
  }
  return { uid, escenario };
}

function initAdmin() {
  if (admin.apps.length) return;
  admin.initializeApp({ projectId });
}

async function main() {
  const { uid, escenario, help } = parseArgs(process.argv);
  if (help) {
    console.log(authHelpText);
    console.log("\nOpciones:");
    console.log("  --uid <TAXISTA_UID>     Obligatorio (Firebase Auth UID del conductor)");
    console.log("  --escenario A|B|C       Default A");
    process.exit(0);
  }
  if (!uid) {
    console.error("Falta --uid <TAXISTA_UID>");
    console.error(authHelpText);
    process.exit(1);
  }
  const data = ESCENARIOS[escenario];
  if (!data) {
    console.error(`Escenario inválido: ${escenario}. Use A, B o C.`);
    process.exit(1);
  }

  initAdmin();
  const ref = admin.firestore().collection(COLECCION).doc(uid);
  const payload = {
    taxistaId: uid,
    saldoTarjeta: data.saldoTarjeta,
    deudaEfectivo: data.deudaEfectivo,
    saldoNetoFinal: data.saldoNetoFinal,
    qaEscenario: escenario,
    qaNota: data.nota,
    ultimaActualizacion: admin.firestore.FieldValue.serverTimestamp(),
  };
  await ref.set(payload, { merge: true });
  console.log(`OK ${COLECCION}/${uid} escenario ${escenario}: saldoNetoFinal=${data.saldoNetoFinal}`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
