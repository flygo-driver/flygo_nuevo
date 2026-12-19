#!/usr/bin/env node
/**
 * Crea usuario Firebase Auth + activa validación AZUL E-Commerce.
 * Uso: node scripts/create_azul_validacion_test_user.mjs --apply
 */
import { createRequire } from "module";
import { spawnSync } from "child_process";
import crypto from "crypto";
import path from "path";
import { fileURLToPath } from "url";

const repoRoot = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const require = createRequire(path.join(repoRoot, "functions", "package.json"));
const { initializeApp, getApps } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");

const args = process.argv.slice(2);
const apply = args.includes("--apply");
const email =
  (args.find((a) => a.startsWith("--email="))?.split("=")[1] ??
    "azul.validacion.ecommerce@openask.test").trim();
const passwordArg = args.find((a) => a.startsWith("--password="))?.split("=")[1];
const password =
  passwordArg?.trim() ||
  `RaiAzul${crypto.randomBytes(4).toString("hex")}!26`;

function initAdmin() {
  if (getApps().length) return;
  initializeApp({ projectId: process.env.GCLOUD_PROJECT ?? "flygo-rd" });
}

async function main() {
  initAdmin();
  const auth = getAuth();
  const db = getFirestore();

  let user;
  try {
    user = await auth.getUserByEmail(email);
    console.log(`[OK] Usuario ya existe: ${user.uid}`);
  } catch (e) {
    if (e.code !== "auth/user-not-found") throw e;
    if (!apply) {
      console.log(`[DRY-RUN] Se crearía usuario ${email}`);
      console.log(`Contraseña propuesta: ${password}`);
      return;
    }
    user = await auth.createUser({
      email,
      password,
      emailVerified: true,
      displayName: "Validación AZUL E-Commerce",
    });
    console.log(`[OK] Usuario creado: ${user.uid}`);
  }

  if (!apply) {
    console.log("Ejecutá con --apply para Firestore + contraseña reset.");
    return;
  }

  await auth.updateUser(user.uid, { password, emailVerified: true });

  await db.collection("usuarios").doc(user.uid).set(
    {
      email,
      rol: "cliente",
      azulEcommerceValidacion: true,
      azulEcommerceValidacionNota: "Certificación Servicios Digitales Popular",
      azulEcommerceValidacionEn: FieldValue.serverTimestamp(),
      creadoPara: "validacion_azul_ecommerce",
    },
    { merge: true },
  );

  const enable = spawnSync(
    process.execPath,
    [
      path.join(repoRoot, "scripts", "azul_ecommerce_validacion_enable.mjs"),
      "--apply",
      "--uid",
      user.uid,
    ],
    { cwd: repoRoot, stdio: "inherit" },
  );

  if (enable.status !== 0) {
    console.error("[WARN] Script enable falló; corré manualmente con --uid", user.uid);
  }

  console.log("\n========== DATOS VALIDACIÓN AZUL ==========");
  console.log("UID:", user.uid);
  console.log("Email:", email);
  console.log("Password:", password);
  console.log("===========================================\n");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});