/**
 * Lectura SOLO — checklist Firestore tarifas (no escribe).
 * GOOGLE_APPLICATION_CREDENTIALS=service-account.json
 * FIREBASE_PROJECT_ID=flygo-rd
 */
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(
  path.join(__dirname, "..", "functions", "package.json"),
);
const admin = require("firebase-admin");

const projectId = process.env.FIREBASE_PROJECT_ID || "flygo-rd";
const paths = [
  "config/tarifas_dinamicas",
  "config/tarifas_tramos",
  "tarifas/general",
];

function checkDinamicas(d) {
  const issues = [];
  if (d.demandaAutomaticaActiva !== true) {
    issues.push("demandaAutomaticaActiva no es true");
  }
  if ((d.pisoAeropuertoSdqCarro ?? 0) < 1000) {
    issues.push(`pisoAeropuertoSdqCarro bajo: ${d.pisoAeropuertoSdqCarro}`);
  }
  return issues;
}

function checkTramos(d) {
  const issues = [];
  if (d.activo !== true) issues.push("tarifas_tramos.activo no es true");
  if (!Array.isArray(d.tramosKm) || d.tramosKm.length < 2) {
    issues.push("tramosKm incompleto");
  }
  return issues;
}

function checkGeneral(d) {
  const issues = [];
  const carro = d.Carro ?? d.carro;
  if (!carro) issues.push("falta Carro en tarifas/general");
  else {
    if ((carro.minimo ?? 0) < 150) issues.push("minimo carro muy bajo");
  }
  return issues;
}

async function main() {
  if (!admin.apps.length) {
    admin.initializeApp({ projectId });
  }
  const db = admin.firestore();
  const report = { ok: true, docs: {} };

  for (const p of paths) {
    const snap = await db.doc(p).get();
    if (!snap.exists) {
      report.docs[p] = { exists: false, issues: ["documento no existe"] };
      report.ok = false;
      continue;
    }
    const data = snap.data();
    let issues = [];
    if (p.includes("dinamicas")) issues = checkDinamicas(data);
    if (p.includes("tramos")) issues = checkTramos(data);
    if (p.includes("general")) issues = checkGeneral(data);
    report.docs[p] = {
      exists: true,
      keys: Object.keys(data).slice(0, 25),
      sample: {
        demandaAutomaticaActiva: data.demandaAutomaticaActiva,
        pisoAeropuertoSdqCarro: data.pisoAeropuertoSdqCarro,
        activoTramos: data.activo,
        tramosKm: data.tramosKm,
      },
      issues,
    };
    if (issues.length) report.ok = false;
  }

  console.log(JSON.stringify(report, null, 2));
  process.exit(report.ok ? 0 : 1);
}

main().catch((e) => {
  console.error(e.message || e);
  process.exit(2);
});