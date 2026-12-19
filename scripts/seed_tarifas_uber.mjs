/**
 * Semilla tarifas competitivas (general + tramos + dinámicas).
 * Uso:
 *   $env:GOOGLE_APPLICATION_CREDENTIALS="c:\dev\flygo_nuevo\service-account.json"
 *   $env:FIREBASE_PROJECT_ID="flygo-rd"
 *   node scripts/seed_tarifas_uber.mjs
 */
process.env.NODE_TLS_REJECT_UNAUTHORIZED = "0";

import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { authHelpText, seedFirestoreDoc } from "./firestore_seed_auth.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(
  path.join(__dirname, "..", "functions", "package.json"),
);
const admin = require("firebase-admin");

const projectId = process.env.FIREBASE_PROJECT_ID || "flygo-rd";
const RUN_TIMEOUT_MS = 30_000;

const patchGeneral = {
  Carro: { base: 55, porKm: 27, minimo: 180 },
  Jeepeta: { base: 80, porKm: 29, minimo: 200 },
  Minivan: { base: 100, porKm: 31, minimo: 250 },
  "Minibús": { base: 85, porKm: 32, minimo: 280 },
  AutobusGuagua: { base: 95, porKm: 34, minimo: 320 },
  motor: { base: 30, porKm: 14, minimo: 80 },
};

const porKmCarro = [27, 25, 23, 26, 31];
const escalar = (f) => porKmCarro.map((x) => Math.round(x * f * 100) / 100);

const patchTramos = {
  activo: true,
  tramosKm: [20, 50, 100, 250],
  minimoLargaDistanciaRd: 1200,
  promoAplicaSoloTramoLocal: true,
  distanciaMaximaCotizableKm: 800,
  porVehiculo: {
    Carro: porKmCarro,
    Jeepeta: escalar(1.1),
    Minivan: escalar(1.14),
    "Minibús": escalar(1.32),
    AutobusGuagua: escalar(1.42),
    motor: [14, 13, 12, 14, 17],
  },
};

const patchDinamicas = {
  demandaAutomaticaActiva: true,
  factorHoraPico: 1.1,
  factorLluvia: 1.14,
  ratioTaponMinimoUrbano: 1.15,
  ratioTaponModerado: 1.25,
  ratioTaponFuerte: 1.4,
  porMinutoModeradoCarro: 4.2,
  porMinutoFuerteCarro: 5.2,
  factorMaximoDemandaUrbano: 1.92,
  factorMaximoDemandaLargaDistancia: 1.35,
  nota: "Semilla tarifas mercado competitivo (2026-11)",
};

async function run() {
  await seedFirestoreDoc({
    projectId,
    admin,
    docPath: "tarifas/general",
    patch: patchGeneral,
  });
  console.log("OK tarifas/general");

  await seedFirestoreDoc({
    projectId,
    admin,
    docPath: "config/tarifas_tramos",
    patch: patchTramos,
  });
  console.log("OK config/tarifas_tramos");

  await seedFirestoreDoc({
    projectId,
    admin,
    docPath: "config/tarifas_dinamicas",
    patch: patchDinamicas,
  });
  console.log("OK config/tarifas_dinamicas");
}

const deadline = new Promise((_, reject) => {
  setTimeout(
    () => reject(new Error(`Timeout: sin respuesta de Firestore en ${RUN_TIMEOUT_MS / 1000}s`)),
    RUN_TIMEOUT_MS,
  );
});

Promise.race([run(), deadline]).catch((e) => {
  console.error(e?.message ?? e);
  console.error("\n" + authHelpText());
  console.error("\n--- Alternativa manual (Firebase Console) ---");
  console.error("tarifas/general:", JSON.stringify(patchGeneral, null, 2));
  console.error("config/tarifas_tramos:", JSON.stringify(patchTramos, null, 2));
  console.error("config/tarifas_dinamicas:", JSON.stringify(patchDinamicas, null, 2));
  process.exit(1);
});
