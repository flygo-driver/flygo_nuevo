/**
 * Merge flags globales giras + AZUL (temporal QA).
 * node scripts/patch_giras_azul_flags_temp.mjs
 */
import { readFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const __dirname = dirname(fileURLToPath(import.meta.url));
const root = join(__dirname, "..");
const require = createRequire(join(root, "functions", "package.json"));
const admin = require("firebase-admin");

const saPath =
  process.env.GOOGLE_APPLICATION_CREDENTIALS ||
  join(root, "service-account.json");

async function readDoc(db, path) {
  const snap = await db.doc(path).get();
  return snap.exists ? snap.data() ?? {} : {};
}

async function main() {
  const sa = JSON.parse(readFileSync(saPath, "utf8"));
  if (!admin.apps.length) {
    admin.initializeApp({
      credential: admin.credential.cert(sa),
      projectId: sa.project_id || "flygo-rd",
    });
  }
  const db = admin.firestore();
  const ts = admin.firestore.FieldValue.serverTimestamp();

  const financePath = "config/finance";
  const girasPath = "config/giras_agencia";

  const financeBefore = await readDoc(db, financePath);
  const girasBefore = await readDoc(db, girasPath);

  const financePatch = { girasAgenciaPagosV2: true };
  const girasPatch = {
    poolPagoTarjetaAzulHabilitado: true,
    comisionPct: 15,
  };

  await db.doc(financePath).set({ ...financePatch, updatedAt: ts }, { merge: true });
  await db.doc(girasPath).set({ ...girasPatch, updatedAt: ts }, { merge: true });

  const financeAfter = await readDoc(db, financePath);
  const girasAfter = await readDoc(db, girasPath);

  console.log("\n=== config/finance ===");
  console.log("Antes:", {
    girasAgenciaPagosV2: financeBefore.girasAgenciaPagosV2,
  });
  console.log("Patch:", financePatch);
  console.log("Después:", {
    girasAgenciaPagosV2: financeAfter.girasAgenciaPagosV2,
  });

  console.log("\n=== config/giras_agencia ===");
  console.log("Antes:", {
    poolPagoTarjetaAzulHabilitado: girasBefore.poolPagoTarjetaAzulHabilitado,
    comisionPct: girasBefore.comisionPct,
  });
  console.log("Patch:", girasPatch);
  console.log("Después:", {
    poolPagoTarjetaAzulHabilitado: girasAfter.poolPagoTarjetaAzulHabilitado,
    comisionPct: girasAfter.comisionPct,
  });

  console.log("\nOK flags globales");
}

main().catch((e) => {
  console.error(e?.message ?? e);
  process.exit(1);
});