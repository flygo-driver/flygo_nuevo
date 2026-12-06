/**
 * Marca gira QA en viajes_pool: girasAgenciaPagosV2 + recaudoModelo central.
 *
 * Uso:
 *   set GOOGLE_APPLICATION_CREDENTIALS=service-account.json
 *   node scripts/patch_gira_qa_pagos_v2.mjs
 *   node scripts/patch_gira_qa_pagos_v2.mjs --id POOL_ID
 */
import { readFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const __dirname = dirname(fileURLToPath(import.meta.url));
const root = join(__dirname, "..");
const require = createRequire(join(root, "functions", "package.json"));
const admin = require("firebase-admin");

const projectId = process.env.FIREBASE_PROJECT_ID || "flygo-rd";
const saPath =
  process.env.GOOGLE_APPLICATION_CREDENTIALS ||
  join(root, "service-account.json");

const explicitId = (() => {
  const i = process.argv.indexOf("--id");
  return i >= 0 ? (process.argv[i + 1] || "").trim() : "";
})();

function tsMillis(raw) {
  if (!raw) return 0;
  if (typeof raw.toMillis === "function") return raw.toMillis();
  if (raw instanceof Date) return raw.getTime();
  return 0;
}

function resumenPool(id, d) {
  const nombre =
    (d.nombreGira || d.titulo || "").toString().trim() ||
    `${d.origenTown ?? "?"} → ${d.destino ?? "?"}`;
  return {
    id,
    nombre,
    estado: (d.estado ?? "").toString(),
    activo: d.activo === true,
    recaudoModelo: (d.recaudoModelo ?? "").toString(),
    girasAgenciaPagosV2: d.girasAgenciaPagosV2 === true,
    precioPorAsiento: d.precioPorAsiento,
    createdAt: tsMillis(d.createdAt),
    fechaSalida: tsMillis(d.fechaSalida ?? d.fecha),
  };
}

function esCandidatoQa(d) {
  const estado = (d.estado ?? "").toString().trim().toLowerCase();
  const ocultos = new Set([
    "cancelado",
    "cancelado_por_admin",
    "finalizado",
    "en_ruta",
  ]);
  if (ocultos.has(estado)) return false;
  if (d.activo === true) return true;
  const permitidos = new Set([
    "abierto",
    "preconfirmado",
    "confirmado",
    "activo",
    "disponible",
    "buscando",
    "publicado",
    "lleno",
  ]);
  return permitidos.has(estado);
}

async function listarCandidatos(db) {
  const byId = new Map();

  async function addSnap(snap, source) {
    for (const doc of snap.docs) {
      const d = doc.data();
      if (!esCandidatoQa(d)) continue;
      const r = resumenPool(doc.id, d);
      r._source = source;
      const prev = byId.get(doc.id);
      if (!prev || r.createdAt > prev.createdAt) byId.set(doc.id, r);
    }
  }

  try {
    await addSnap(
      await db.collection("viajes_pool").where("activo", "==", true).limit(25).get(),
      "activo==true",
    );
  } catch (e) {
    console.warn("Query activo==true:", e.message);
  }

  try {
    await addSnap(
      await db
        .collection("viajes_pool")
        .where("estado", "==", "publicado")
        .limit(25)
        .get(),
      'estado=="publicado"',
    );
  } catch (e) {
    console.warn('Query estado=="publicado":', e.message);
  }

  try {
    await addSnap(
      await db
        .collection("viajes_pool")
        .where("estado", "==", "abierto")
        .limit(25)
        .get(),
      'estado=="abierto"',
    );
  } catch (e) {
    console.warn('Query estado=="abierto":', e.message);
  }

  try {
    await addSnap(
      await db
        .collection("viajes_pool")
        .orderBy("createdAt", "desc")
        .limit(40)
        .get(),
      "orderBy createdAt desc",
    );
  } catch (e) {
    console.warn("orderBy createdAt:", e.message);
    const snap = await db.collection("viajes_pool").limit(40).get();
    await addSnap(snap, "limit 40 sin order");
  }

  const lista = [...byId.values()].sort((a, b) => b.createdAt - a.createdAt);
  return lista;
}

async function main() {
  const sa = JSON.parse(readFileSync(saPath, "utf8"));
  if (!admin.apps.length) {
    admin.initializeApp({
      credential: admin.credential.cert(sa),
      projectId: sa.project_id || projectId,
    });
  }
  const db = admin.firestore();

  let targetId = explicitId;
  let candidatos = [];

  if (targetId) {
    const snap = await db.collection("viajes_pool").doc(targetId).get();
    if (!snap.exists) {
      console.error("No existe viajes_pool/" + targetId);
      process.exit(1);
    }
    candidatos = [resumenPool(snap.id, snap.data())];
  } else {
    candidatos = await listarCandidatos(db);
    if (candidatos.length === 0) {
      console.log(
        "No encontré ninguna gira activa (activo:true / estado publicado o abierto).",
      );
      console.log("Pásame el poolId manualmente: node scripts/patch_gira_qa_pagos_v2.mjs --id <ID>");
      process.exit(2);
    }
    targetId = candidatos[0].id;
  }

  console.log("\n=== Giras candidatas (más recientes primero) ===");
  for (const c of candidatos.slice(0, 15)) {
    console.log(
      `- ${c.id} | ${c.nombre} | estado=${c.estado} activo=${c.activo} | ` +
        `recaudo=${c.recaudoModelo || "(vacío)"} v2=${c.girasAgenciaPagosV2} | ` +
        `precio=${c.precioPorAsiento ?? "?"}${c._source ? ` [${c._source}]` : ""}`,
    );
  }

  const ref = db.collection("viajes_pool").doc(targetId);
  const before = (await ref.get()).data() ?? {};

  const patch = {
    girasAgenciaPagosV2: true,
    recaudoModelo: "central",
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };

  await ref.set(patch, { merge: true });
  const after = (await ref.get()).data() ?? {};

  console.log("\n=== Actualizado ===");
  console.log("Documento:", targetId);
  console.log("Antes:", {
    girasAgenciaPagosV2: before.girasAgenciaPagosV2,
    recaudoModelo: before.recaudoModelo,
    estado: before.estado,
    activo: before.activo,
  });
  console.log("Después:", {
    girasAgenciaPagosV2: after.girasAgenciaPagosV2,
    recaudoModelo: after.recaudoModelo,
    estado: after.estado,
    activo: after.activo,
  });
  console.log("\nOK");
}

main().catch((e) => {
  console.error(e?.message ?? e);
  process.exit(1);
});