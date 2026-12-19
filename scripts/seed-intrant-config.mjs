/**
 * Seed config/intrant en flygo-rd (bloqueo flexible OFF por defecto).
 *
 * NO se ejecuta automáticamente. Manual:
 *
 *   gcloud auth application-default login
 *   gcloud config set project flygo-rd
 *   node scripts/seed-intrant-config.mjs
 *
 * Alternativa OAuth:
 *   gcloud auth login && gcloud config set project flygo-rd
 *   node scripts/seed-intrant-config.mjs
 */
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import path from "node:path";

import { seedConfigDocs } from "./firestore_seed_auth.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(
  path.join(__dirname, "..", "functions", "package.json"),
);
const admin = require("firebase-admin");

const projectId = process.env.FIREBASE_PROJECT_ID || "flygo-rd";

const patches = {
  intrant: {
    intrantBloqueoActivo: false,
    intrantFechaActivacion: null,
    nota: "NT 001-2021 INTRANT — bloqueo flexible (default informativo)",
  },
};

await seedConfigDocs({ projectId, admin, patches });
console.log(`OK config/intrant en proyecto ${projectId}`);